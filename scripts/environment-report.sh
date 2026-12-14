#!/usr/bin/env bash
set -euo pipefail

: "${AZURE_RESOURCE_GROUP:?}" "${STAGE:=dev}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

COMMIT="${GITHUB_SHA:-$(git rev-parse HEAD)}"
mkdir -p temp/reports

FRONTEND_APP_BASE="$(az group show --name "$AZURE_RESOURCE_GROUP" --query 'tags.frontendAppBase' -o tsv)"
BACKEND_APP_BASE="$(az group show --name "$AZURE_RESOURCE_GROUP" --query 'tags.backendAppBase' -o tsv)"
DATABASE_APP_BASE="$(az group show --name "$AZURE_RESOURCE_GROUP" --query 'tags.databaseAppBase' -o tsv)"

total=3
passed=0

for app in "${FRONTEND_APP_BASE}-${STAGE}" "${BACKEND_APP_BASE}-${STAGE}" "${DATABASE_APP_BASE}-${STAGE}"; do
  provisioning="$(az containerapp show -g "$AZURE_RESOURCE_GROUP" -n "$app" --query 'properties.provisioningState' -o tsv 2>/dev/null || true)"
  if [[ "$provisioning" == Succeeded ]]; then
    passed=$((passed + 1))
  fi
done

if [[ "$total" -eq 0 ]]; then
  score=0.00
else
  score="$(awk "BEGIN { printf \"%.2f\", ($passed / $total) * 100 }")"
fi

{
  echo '# Environment Report'
  echo
  echo "- Commit: $COMMIT"
  echo "- Stage: $STAGE"
  echo "- Generated at: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "- Runtime: Azure Container Apps"
  echo "- Platform: Azure"
  echo "- OS: Managed Linux containers"
  echo "- Container status: $passed of $total provisioned"
  echo "- Infrastructure checks: $passed of $total passed"
  echo "- Score: $score"
} > temp/reports/environment_report.md

cat temp/reports/environment_report.md
