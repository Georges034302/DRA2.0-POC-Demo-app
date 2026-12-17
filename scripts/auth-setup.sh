#!/usr/bin/env bash
set -euo pipefail

# One-time, local-only: creates the Azure OIDC app registration (if missing),
# creates the target resource group, and pushes identifiers to GitHub Actions
# variables. Run before env-setup.sh. Reads AZURE_RESOURCE_GROUP, AZURE_LOCATION
# from .env (same file Docker Compose uses — see .env.example).

# Prevents Git Bash on Windows from rewriting --scope "/subscriptions/..." into a local file path.
export MSYS_NO_PATHCONV=1

REPO_ROOT="$(git rev-parse --show-toplevel)"
ENV_FILE="$REPO_ROOT/.env"
ENV_EXAMPLE="$REPO_ROOT/.env.example"

# Bootstrap .env from the template on first run, same as the documented local setup flow.
if [[ ! -f "$ENV_FILE" ]]; then
  cp "$ENV_EXAMPLE" "$ENV_FILE"
  echo "Created $ENV_FILE from .env.example."
fi

# Loads every KEY=VALUE line from .env into the environment. Parsed line-by-line
# rather than `source`d, so stray shell syntax in .env can't execute.
load_env() {
  while IFS='=' read -r key value; do
    [[ "$key" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
    export "$key=$value"
  done < <(grep -v '^[[:space:]]*#' "$ENV_FILE" | grep '=')
}

# Upserts KEY=VALUE into .env, replacing an existing line for KEY or appending it.
env_set() {
  if grep -qE "^$1=" "$ENV_FILE"; then
    sed -i "s#^$1=.*#$1=$2#" "$ENV_FILE"
  else
    printf '%s=%s\n' "$1" "$2" >> "$ENV_FILE"
  fi
}

load_env

# Default project values, used only if .env leaves these blank; persisted so every
# later run (and env-setup.sh) reuses the same resource group/location.
DEFAULT_RESOURCE_GROUP="dra2-rg"
DEFAULT_LOCATION="australiaeast"

if [[ -z "${AZURE_RESOURCE_GROUP:-}" ]]; then
  AZURE_RESOURCE_GROUP="$DEFAULT_RESOURCE_GROUP"
  env_set AZURE_RESOURCE_GROUP "$AZURE_RESOURCE_GROUP"
fi
if [[ -z "${AZURE_LOCATION:-}" ]]; then
  AZURE_LOCATION="$DEFAULT_LOCATION"
  env_set AZURE_LOCATION "$AZURE_LOCATION"
fi

# Re-load .env so the rest of the script sees exactly what was just saved.
load_env

# Required so the resource group can be created here and User Access Administrator
# scoped to it (narrower than subscription-wide) instead of the whole subscription.
: "${AZURE_RESOURCE_GROUP:?Set AZURE_RESOURCE_GROUP in .env}" "${AZURE_LOCATION:?Set AZURE_LOCATION in .env}"

APP_DISPLAY_NAME="${AZURE_OIDC_APP_NAME:-dra2-github-oidc}"
FED_CRED_NAME="dra2-github-actions"

echo "=== DRA 2.0 Auth Setup ==="

# Interactive Azure login; required before any az CLI call below can resolve an account.
az login
echo "Logged in to Azure."

# Only prompt for GitHub login if there's no existing authenticated session.
if ! gh auth status >/dev/null 2>&1; then
  gh auth login
  echo "Logged in to GitHub."
fi

# Resolve this repo's slug and current branch; both feed the OIDC subject claim below.
REPO_URL="$(git config --get remote.origin.url)"
REPO_SLUG="$(echo "$REPO_URL" | sed -E 's#(git@github.com:|https://github.com/)##; s#\.git$##')"
BRANCH="$(git rev-parse --abbrev-ref HEAD)"

# A detached HEAD would otherwise silently bake the literal branch name "HEAD" into the
# OIDC subject claim below, producing a federated credential that can never match a real ref.
if [[ "$BRANCH" == HEAD ]]; then
  echo 'Not currently on a branch (detached HEAD). Check out the branch CI should trust and re-run.' >&2
  exit 1
fi

# Pull subscription/tenant IDs from the active Azure login, and look up any existing
# app registration so this script can be re-run without creating duplicates.
SUBSCRIPTION_ID="$(az account show --query id -o tsv)"
TENANT_ID="$(az account show --query tenantId -o tsv)"

# Guard against silently attaching credentials/roles to the wrong app if a duplicate
# display name exists — fail instead of blindly taking the first match.
APP_MATCHES="$(az ad app list --display-name "$APP_DISPLAY_NAME" --query 'length(@)' -o tsv)"
if [[ "$APP_MATCHES" -gt 1 ]]; then
  echo "Found $APP_MATCHES app registrations named '$APP_DISPLAY_NAME' — expected at most one. Resolve the duplicate(s) in Azure AD and re-run." >&2
  exit 1
fi
CLIENT_ID="$(az ad app list --display-name "$APP_DISPLAY_NAME" --query '[0].appId' -o tsv)"

# Fail fast with actionable guidance if the logged-in account has no subscription selected.
if [[ -z "$SUBSCRIPTION_ID" ]]; then
  echo 'No active subscription found on the current Azure login.'
  echo "Run 'az account list --output table' to see available subscriptions, then 'az account set --subscription <id>' and re-run this script."
  exit 1
fi

# Create the app registration + service principal only on first run; reuse it otherwise.
if [[ -z "$CLIENT_ID" ]]; then
  echo "No app registration named '$APP_DISPLAY_NAME' found. Creating it..."
  CLIENT_ID="$(az ad app create --display-name "$APP_DISPLAY_NAME" --query appId -o tsv)"
  az ad sp create --id "$CLIENT_ID"
  echo 'Created app registration.'
else
  echo "Found existing app registration '$APP_DISPLAY_NAME'."
  # The app can outlive its service principal (e.g. someone deleted the SP separately);
  # recreate it if missing so the role assignments below have an identity to attach to.
  if ! az ad sp show --id "$CLIENT_ID" >/dev/null 2>&1; then
    echo 'Service principal missing for existing app. Creating it...'
    az ad sp create --id "$CLIENT_ID"
  fi
fi
echo 'Fetched subscription ID, tenant ID, and client ID from Azure.'

# Create the resource group (idempotent — a no-op update if it already exists) so the
# User Access Administrator grant below can be scoped to it instead of the subscription.
# env-setup.sh will later find this RG present and add its ACR/Container Apps tags.
az group create --name "$AZURE_RESOURCE_GROUP" --location "$AZURE_LOCATION" --output none
RESOURCE_GROUP_SCOPE="/subscriptions/$SUBSCRIPTION_ID/resourceGroups/$AZURE_RESOURCE_GROUP"
echo "Ensured resource group '$AZURE_RESOURCE_GROUP' exists."

# Re-synced on every run (not just at app creation) because GitHub's OIDC subject claim
# changes if the repo/owner is renamed or transferred, which would otherwise silently
# break login until this credential is brought back in line with the current repo identity.
OWNER_NAME="$(echo "$REPO_SLUG" | cut -d/ -f1)"
REPO_NAME="$(echo "$REPO_SLUG" | cut -d/ -f2)"
OWNER_ID="$(gh api "repos/${REPO_SLUG}" --jq '.owner.id')"
REPO_ID="$(gh api "repos/${REPO_SLUG}" --jq '.id')"
SUBJECT="repo:${OWNER_NAME}@${OWNER_ID}/${REPO_NAME}@${REPO_ID}:ref:refs/heads/${BRANCH}"

# Check whether a federated credential with this name already exists, so we know
# whether to create or update it below. Guard against the list query ever matching
# more than one entry (same defensive pattern as the app-registration lookup above).
FED_CRED_MATCHES="$(az ad app federated-credential list --id "$CLIENT_ID" --query "length([?name=='$FED_CRED_NAME'])" -o tsv 2>/dev/null || echo 0)"
if [[ "$FED_CRED_MATCHES" -gt 1 ]]; then
  echo "Found $FED_CRED_MATCHES federated credentials named '$FED_CRED_NAME' on this app — expected at most one." >&2
  exit 1
fi
EXISTING_FED_CRED="$(az ad app federated-credential list --id "$CLIENT_ID" --query "[?name=='$FED_CRED_NAME'].id" -o tsv 2>/dev/null || true)"

FED_CRED_PARAMS="{\"name\":\"${FED_CRED_NAME}\",\"issuer\":\"https://token.actions.githubusercontent.com\",\"subject\":\"${SUBJECT}\",\"audiences\":[\"api://AzureADTokenExchange\"]}"

# Create the federated credential on first run, or update it on later runs so the
# subject claim stays in sync with the current repo identity/branch.
if [[ -z "$EXISTING_FED_CRED" ]]; then
  az ad app federated-credential create --id "$CLIENT_ID" --parameters "$FED_CRED_PARAMS"
  echo "Created federated credential with subject '$SUBJECT'."
else
  az ad app federated-credential update --id "$CLIENT_ID" --federated-credential-id "$FED_CRED_NAME" --parameters "$FED_CRED_PARAMS"
  echo "Synced federated credential to subject '$SUBJECT'."
fi

# Checked independently of app creation above: an earlier run may have created the app but
# failed before granting roles, so re-check/grant on every run rather than assuming it's done.
EXISTING_CONTRIBUTOR="$(az role assignment list --assignee "$CLIENT_ID" --role Contributor --scope "/subscriptions/$SUBSCRIPTION_ID" --query '[0].id' -o tsv 2>/dev/null || true)"

# Grant Contributor on the subscription only if it isn't already assigned.
if [[ -z "$EXISTING_CONTRIBUTOR" ]]; then
  az role assignment create \
    --assignee "$CLIENT_ID" \
    --role Contributor \
    --scope "/subscriptions/$SUBSCRIPTION_ID"
  echo 'Granted Contributor role.'
else
  echo 'Contributor role already assigned.'
fi

# Contributor alone isn't enough for AcrPull auto-grant in deploy.sh. Scoped to the
# resource group only — this role can grant other identities any permission, so it
# must not be subscription-wide.
EXISTING_UAA="$(az role assignment list --assignee "$CLIENT_ID" --role 'User Access Administrator' --scope "$RESOURCE_GROUP_SCOPE" --query '[0].id' -o tsv 2>/dev/null || true)"

# Grant User Access Administrator only if it isn't already assigned.
if [[ -z "$EXISTING_UAA" ]]; then
  az role assignment create \
    --assignee "$CLIENT_ID" \
    --role 'User Access Administrator' \
    --scope "$RESOURCE_GROUP_SCOPE"
  echo "Granted User Access Administrator role, scoped to resource group '$AZURE_RESOURCE_GROUP' (needed for AcrPull role assignments in deploy.sh)."
else
  echo 'User Access Administrator role already assigned.'
fi

# Publish the identifiers CI needs to authenticate via OIDC (azure/login action), plus
# the resource group name env-setup.sh and later CI jobs expect, as GitHub Actions
# secrets (referenced as secrets.* in ci-cd.yml, per user preference to keep them out
# of the publicly-readable Variables list even though they aren't credentials on their own).
gh secret set AZURE_SUBSCRIPTION_ID --body "$SUBSCRIPTION_ID"
gh secret set AZURE_TENANT_ID --body "$TENANT_ID"
gh secret set AZURE_CLIENT_ID --body "$CLIENT_ID"
gh secret set AZURE_RESOURCE_GROUP --body "$AZURE_RESOURCE_GROUP"
echo 'Pushed AZURE_SUBSCRIPTION_ID, AZURE_TENANT_ID, AZURE_CLIENT_ID, and AZURE_RESOURCE_GROUP to GitHub Actions secrets.'

echo '=== Auth Setup Complete ==='
