#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

COMMIT="${GITHUB_SHA:-$(git rev-parse HEAD)}"
REPORT="temp/reports/security_report.md"
mkdir -p temp/reports

set +e
python3 -m pytest tests/post-commit/test_security.py tests/pre-commit/test_secrets_scan.py tests/pre-commit/test_dependency_audit.py -q
exit_code=$?
set -e

critical=0
high=0
medium=0
warning=0
informational=0

score=100.00
if [[ "$exit_code" != 0 ]]; then
  high=1
  score=0.00
fi

{
  echo '# Security Report'
  echo
  echo "- Commit: $COMMIT"
  echo "- Stage: dev"
  echo "- Generated at: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "- Critical findings: $critical"
  echo "- High findings: $high"
  echo "- Medium findings: $medium"
  echo "- Warning findings: $warning"
  echo "- Informational findings: $informational"
  echo "- Score: $score"
} > "$REPORT"

cat "$REPORT"
exit "$exit_code"
