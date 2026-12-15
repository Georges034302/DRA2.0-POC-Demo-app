#!/usr/bin/env bash
set -euo pipefail

: "${AZURE_RESOURCE_GROUP:?}" "${STAGE:?Set STAGE=dev or STAGE=prod}"
: "${INTERNAL_API_TOKEN:?}" "${DEMO_USERNAME:?}" "${DEMO_PASSWORD:?}" "${SECRET_KEY:?}"
: "${GITHUB_SHA:?}" "${BUILD_MANIFEST:?}"

if [[ "$STAGE" != dev && "$STAGE" != prod ]]; then
  echo 'STAGE must be dev or prod' >&2
  exit 1
fi

MANIFEST_COMMIT="$(jq -r '.commit' "$BUILD_MANIFEST")"
if [[ "$MANIFEST_COMMIT" != "$GITHUB_SHA" ]]; then
  echo 'Build manifest commit mismatch' >&2
  exit 1
fi

DB_IMAGE="$(jq -r '.images.database' "$BUILD_MANIFEST")"
BACK_IMAGE="$(jq -r '.images.backend' "$BUILD_MANIFEST")"
FRONT_IMAGE="$(jq -r '.images.frontend' "$BUILD_MANIFEST")"

DIGEST_RE='^[[:alnum:]_.-]+\.azurecr\.io/[[:alnum:]_.-]+@sha256:[a-f0-9]{64}$'
for image in "$DB_IMAGE" "$BACK_IMAGE" "$FRONT_IMAGE"; do
  if [[ ! "$image" =~ $DIGEST_RE ]]; then
    echo "Invalid image digest: $image" >&2
    exit 1
  fi
done

if [[ "$STAGE" == prod ]]; then
  APPROVED_MANIFEST="${APPROVED_BUILD_MANIFEST:-$BUILD_MANIFEST}"
  if [[ ! -f "$APPROVED_MANIFEST" ]]; then
    echo "Approved build manifest not found: $APPROVED_MANIFEST" >&2
    exit 1
  fi

  APPROVED_COMMIT="$(jq -r '.commit' "$APPROVED_MANIFEST")"
  APPROVED_DB_IMAGE="$(jq -r '.images.database' "$APPROVED_MANIFEST")"
  APPROVED_BACK_IMAGE="$(jq -r '.images.backend' "$APPROVED_MANIFEST")"
  APPROVED_FRONT_IMAGE="$(jq -r '.images.frontend' "$APPROVED_MANIFEST")"

  if [[ "$APPROVED_COMMIT" != "$GITHUB_SHA" ]] ||
     [[ "$APPROVED_DB_IMAGE" != "$DB_IMAGE" ]] ||
     [[ "$APPROVED_BACK_IMAGE" != "$BACK_IMAGE" ]] ||
     [[ "$APPROVED_FRONT_IMAGE" != "$FRONT_IMAGE" ]]; then
    echo 'Production manifest does not match the reviewed dev build manifest' >&2
    exit 1
  fi
fi

REGISTRY_NAME="$(az group show --name "$AZURE_RESOURCE_GROUP" --query 'tags.registryName' -o tsv)"
FRONTEND_APP_BASE="$(az group show --name "$AZURE_RESOURCE_GROUP" --query 'tags.frontendAppBase' -o tsv)"
BACKEND_APP_BASE="$(az group show --name "$AZURE_RESOURCE_GROUP" --query 'tags.backendAppBase' -o tsv)"
DATABASE_APP_BASE="$(az group show --name "$AZURE_RESOURCE_GROUP" --query 'tags.databaseAppBase' -o tsv)"
AZURE_CONTAINERAPPS_ENV="$(az group show --name "$AZURE_RESOURCE_GROUP" --query 'tags.envName' -o tsv)"

if [[ -z "$REGISTRY_NAME" || -z "$FRONTEND_APP_BASE" || -z "$BACKEND_APP_BASE" || -z "$DATABASE_APP_BASE" || -z "$AZURE_CONTAINERAPPS_ENV" ]]; then
  echo "Resource group $AZURE_RESOURCE_GROUP is missing deployment tags. Run scripts/env-setup.sh first." >&2
  exit 1
fi

FRONTEND_APP="${FRONTEND_APP_BASE}-${STAGE}"
BACKEND_APP="${BACKEND_APP_BASE}-${STAGE}"
DATABASE_APP="${DATABASE_APP_BASE}-${STAGE}"

REGISTRY="$(az acr show -n "$REGISTRY_NAME" --query loginServer -o tsv)"
ACR_ID="$(az acr show -n "$REGISTRY_NAME" --query id -o tsv)"

ensure_app() {
  local name="$1" port="$2" ingress="$3"

  if ! az containerapp show -g "$AZURE_RESOURCE_GROUP" -n "$name" >/dev/null 2>&1; then
    az containerapp create -g "$AZURE_RESOURCE_GROUP" -n "$name" \
      --environment "$AZURE_CONTAINERAPPS_ENV" \
      --image mcr.microsoft.com/azuredocs/containerapps-helloworld:latest \
      --ingress "$ingress" --target-port "$port" --system-assigned \
      --min-replicas 1 --max-replicas 1 --output none
  fi

  local principal
  principal="$(az containerapp identity assign -g "$AZURE_RESOURCE_GROUP" -n "$name" --system-assigned --query principalId -o tsv)"

  if [[ -z "$principal" || "$principal" == None ]]; then
    principal="$(az containerapp show -g "$AZURE_RESOURCE_GROUP" -n "$name" --query identity.principalId -o tsv)"
  fi

  if [[ -z "$principal" || "$principal" == None ]]; then
    echo 'Managed identity missing' >&2
    return 1
  fi

  if ! az role assignment list --assignee "$principal" --role AcrPull --scope "$ACR_ID" --query '[0].id' -o tsv | grep -q .; then
    az role assignment create --assignee-object-id "$principal" --assignee-principal-type ServicePrincipal \
      --role AcrPull --scope "$ACR_ID" -o none
  fi

  az containerapp registry set -g "$AZURE_RESOURCE_GROUP" -n "$name" --server "$REGISTRY" --identity system -o none
}

ensure_app "$DATABASE_APP" 5001 internal
az containerapp secret set -g "$AZURE_RESOURCE_GROUP" -n "$DATABASE_APP" \
  --secrets "service-token=$INTERNAL_API_TOKEN" -o none
az containerapp update -g "$AZURE_RESOURCE_GROUP" -n "$DATABASE_APP" --image "$DB_IMAGE" \
  --set-env-vars DATABASE_PATH=/data/tasks.db INTERNAL_API_TOKEN=secretref:service-token -o none
DB_FQDN="$(az containerapp show -g "$AZURE_RESOURCE_GROUP" -n "$DATABASE_APP" --query properties.configuration.ingress.fqdn -o tsv)"
[[ -n "$DB_FQDN" ]] || exit 1

ensure_app "$BACKEND_APP" 5000 internal
az containerapp secret set -g "$AZURE_RESOURCE_GROUP" -n "$BACKEND_APP" \
  --secrets "service-token=$INTERNAL_API_TOKEN" "secret-key=$SECRET_KEY" "demo-user=$DEMO_USERNAME" "demo-password=$DEMO_PASSWORD" -o none
az containerapp update -g "$AZURE_RESOURCE_GROUP" -n "$BACKEND_APP" --image "$BACK_IMAGE" \
  --set-env-vars "DATABASE_SERVICE_URL=https://$DB_FQDN" INTERNAL_API_TOKEN=secretref:service-token \
  SECRET_KEY=secretref:secret-key DEMO_USERNAME=secretref:demo-user DEMO_PASSWORD=secretref:demo-password -o none
BACK_FQDN="$(az containerapp show -g "$AZURE_RESOURCE_GROUP" -n "$BACKEND_APP" --query properties.configuration.ingress.fqdn -o tsv)"
[[ -n "$BACK_FQDN" ]] || exit 1

ensure_app "$FRONTEND_APP" 80 external
az containerapp secret set -g "$AZURE_RESOURCE_GROUP" -n "$FRONTEND_APP" \
  --secrets "service-token=$INTERNAL_API_TOKEN" -o none
az containerapp update -g "$AZURE_RESOURCE_GROUP" -n "$FRONTEND_APP" --image "$FRONT_IMAGE" \
  --set-env-vars "BACKEND_URL=https://$BACK_FQDN" INTERNAL_API_TOKEN=secretref:service-token -o none
FQDN="$(az containerapp show -g "$AZURE_RESOURCE_GROUP" -n "$FRONTEND_APP" --query properties.configuration.ingress.fqdn -o tsv)"

deployment_passed=0
deployment_total=3
for app in "$DATABASE_APP" "$BACKEND_APP" "$FRONTEND_APP"; do
  provisioning="$(az containerapp show -g "$AZURE_RESOURCE_GROUP" -n "$app" --query properties.provisioningState -o tsv 2>/dev/null || true)"
  if [[ "$provisioning" == Succeeded ]]; then
    deployment_passed=$((deployment_passed + 1))
  fi
done

if [[ -n "$DB_FQDN" && -n "$BACK_FQDN" && -n "$FQDN" ]]; then
  deployment_passed=$deployment_passed
else
  deployment_passed=0
fi

deployment_score="$(awk "BEGIN { printf \"%.2f\", ($deployment_passed / $deployment_total) * 100 }")"

mkdir -p temp/reports
cat > temp/reports/deployment_report.md <<EOF
# Deployment Report

- Commit: $GITHUB_SHA
- Stage: $STAGE
- Generated at: $(date -u +%Y-%m-%dT%H:%M:%SZ)

## Services

| Service | App Name | Image Digest | FQDN |
|---|---|---|---|
| database | $DATABASE_APP | $DB_IMAGE | $DB_FQDN |
| backend | $BACKEND_APP | $BACK_IMAGE | $BACK_FQDN |
| frontend | $FRONTEND_APP | $FRONT_IMAGE | $FQDN |

- Score: $deployment_score
EOF

cat temp/reports/deployment_report.md
echo "Frontend ($STAGE): https://$FQDN"
