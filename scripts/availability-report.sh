#!/usr/bin/env bash
set -euo pipefail

: "${AZURE_RESOURCE_GROUP:?}" "${STAGE:=dev}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

COMMIT="${GITHUB_SHA:-$(git rev-parse HEAD)}"
mkdir -p temp/reports

FRONTEND_APP_BASE="$(az group show --name "$AZURE_RESOURCE_GROUP" --query 'tags.frontendAppBase' -o tsv)"
fqdn="$(az containerapp show -g "$AZURE_RESOURCE_GROUP" -n "${FRONTEND_APP_BASE}-${STAGE}" --query 'properties.configuration.ingress.fqdn' -o tsv 2>/dev/null || true)"

total=3
successful=0
latency='unavailable'
error_rate='unavailable'

if [[ -n "$fqdn" ]]; then
  for attempt in 1 2 3; do
    if curl_output="$(curl -sS --fail --max-time 25 -w '|%{http_code}|%{time_total}' "https://$fqdn/health" 2>/dev/null)"; then
      successful=$((successful + 1))
      latency="${curl_output##*|}s"
    fi
  done
fi

if [[ "$total" -eq 0 ]]; then
  score=0.00
else
  score="$(awk "BEGIN { printf \"%.2f\", ($successful / $total) * 100 }")"
fi
if [[ "$successful" == "$total" ]]; then
  error_rate='0.00%'
else
  error_rate="$(awk "BEGIN { printf \"%.2f%%\", (($total - $successful) / $total) * 100 }")"
fi

{
  echo '# Availability Report'
  echo
  echo "- Commit: $COMMIT"
  echo "- Stage: $STAGE"
  echo "- Generated at: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "- Endpoint: ${fqdn:+https://$fqdn/health}"
  echo "- Reachable: $([[ "$successful" -gt 0 ]] && echo Yes || echo No)"
  echo "- Latency: $latency"
  echo "- Error rate: $error_rate"
  echo "- Resilience checks: $successful of $total probes succeeded"
  echo "- Score: $score"
} > temp/reports/availability_report.md

cat temp/reports/availability_report.md
