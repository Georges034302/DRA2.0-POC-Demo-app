#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

: "${BROKER_IMAGE_DIGEST:?Set the private GHCR image by immutable digest}"
: "${GHCR_READ_TOKEN:?}" "${GHCR_USER:?}" "${GITHUB_SHA:?}" "${GITHUB_REPOSITORY:?}"
: "${AI_PROVIDER:?}"

case "$AI_PROVIDER" in
  gemini)
    : "${GEMINI_API_KEY:?}" "${GEMINI_MODEL:?}"
    ;;
  groq)
    : "${GROQ_API_KEY:?}" "${GROQ_MODEL:?}"
    ;;
  *)
    echo 'AI_PROVIDER must be gemini or groq' >&2
    exit 1
    ;;
esac

if [[ ! "$BROKER_IMAGE_DIGEST" =~ ^ghcr\.io/[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+@sha256:[a-f0-9]{64}$ ]]; then
  echo 'BROKER_IMAGE_DIGEST must be a GHCR sha256 digest' >&2
  exit 1
fi

# Evidence bundle reviewed before production promotion.
REPORTS=(
  test_report.md
  build_report.md
  deployment_report.md
  security_report.md
  environment_report.md
  availability_report.md
  health_report.md
)
for report in "${REPORTS[@]}"; do
  if [[ ! -f "temp/reports/$report" ]]; then
    echo "Missing temp/reports/$report — all seven evidence reports are required" >&2
    exit 1
  fi
done

IN="${BROKER_INPUT_DIR:-${RUNNER_TEMP:-/tmp}/dra-broker-input}"
OUT="${BROKER_OUTPUT_DIR:-${RUNNER_TEMP:-/tmp}/dra-broker-output}"
mkdir -p "$IN" "$OUT"
chmod 700 "$IN" "$OUT"

for report in "${REPORTS[@]}"; do
  # Broker accepts UTF-8 evidence <= 128 KiB per file.
  head -c 120000 "temp/reports/$report" > "$IN/$report"
done

# This review happens after the dev-stage deployment but before production promotion.
jq -n \
  --arg mode pre_deploy \
  --arg repository "$GITHUB_REPOSITORY" \
  --arg commit "$GITHUB_SHA" \
  --argjson evidence "$(printf '%s\n' "${REPORTS[@]}" | jq -R . | jq -s .)" \
  '{mode: $mode, repository: $repository, commit: $commit, evidence: $evidence}' \
  > "$IN/request.json"

printf '%s' "$GHCR_READ_TOKEN" | docker login ghcr.io -u "$GHCR_USER" --password-stdin >/dev/null
docker pull "$BROKER_IMAGE_DIGEST" >/dev/null

set +e
docker run --rm --user "$(id -u):$(id -g)" --read-only --cap-drop=ALL \
  --security-opt=no-new-privileges \
  -v "$IN:/evidence:ro" -v "$IN/request.json:/request.json:ro" -v "$OUT:/output" \
  -e AI_PROVIDER -e GEMINI_API_KEY -e GEMINI_MODEL -e GROQ_API_KEY -e GROQ_MODEL \
  "$BROKER_IMAGE_DIGEST" --request /request.json --evidence-dir /evidence \
  --output /output/result.json --provider "$AI_PROVIDER"
exit_code=$?
set -e

# Outcome is treated as untrusted until it matches the scanner's exit code contract.
decision='ERROR'
if outcome="$(jq -r '.outcome // "ERROR"' "$OUT/result.json" 2>/dev/null)"; then
  case "$outcome" in
    PASS) expected_code=0 ;;
    FAIL) expected_code=10 ;;
    ERROR) expected_code=30 ;;
    *) expected_code=-1 ;;
  esac
  if [[ "$expected_code" == "$exit_code" ]]; then
    if [[ "$outcome" == PASS ]]; then
      if jq -e '
        ((.metrics.confidence_percent | type) == "number")
        and (.metrics.confidence_percent >= 99.99)
        and (.metrics.confidence_percent <= 100)
        and ((.metrics.review_scores.tests | type) == "number")
        and ((.metrics.review_scores.build | type) == "number")
        and ((.metrics.review_scores.deployment | type) == "number")
        and ((.metrics.review_scores.security | type) == "number")
        and ((.metrics.review_scores.environment | type) == "number")
        and ((.metrics.review_scores.availability | type) == "number")
        and ((.metrics.review_scores.health | type) == "number")
        and (.metrics.review_scores.tests >= 0 and .metrics.review_scores.tests <= 100)
        and (.metrics.review_scores.build >= 0 and .metrics.review_scores.build <= 100)
        and (.metrics.review_scores.deployment >= 0 and .metrics.review_scores.deployment <= 100)
        and (.metrics.review_scores.security >= 0 and .metrics.review_scores.security <= 100)
        and (.metrics.review_scores.environment >= 0 and .metrics.review_scores.environment <= 100)
        and (.metrics.review_scores.availability >= 0 and .metrics.review_scores.availability <= 100)
        and (.metrics.review_scores.health >= 0 and .metrics.review_scores.health <= 100)
        and (.metrics.confidence_percent == ((([
          .metrics.review_scores.tests,
          .metrics.review_scores.build,
          .metrics.review_scores.deployment,
          .metrics.review_scores.security,
          .metrics.review_scores.environment,
          .metrics.review_scores.availability,
          .metrics.review_scores.health
        ] | add) / 7 * 100 | round) / 100))
      ' "$OUT/result.json" >/dev/null 2>&1; then
        if jq -e '
          ([.findings[]?.severity] | index("CRITICAL") == null)
          and ([.findings[]?.severity] | index("HIGH") == null)
          and ([.findings[]?.severity] | index("MEDIUM") == null)
        ' "$OUT/result.json" >/dev/null 2>&1; then
          decision="$outcome"
        else
          decision='FAIL'
        fi
      else
        decision='ERROR'
      fi
    else
      decision="$outcome"
    fi
  fi
fi

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "decision=$decision" >> "$GITHUB_OUTPUT"
  if [[ "$decision" == PASS ]]; then
    confidence="$(jq -r '.metrics.confidence_percent' "$OUT/result.json")"
  else
    confidence='0.00'
  fi
  echo "confidence=$confidence" >> "$GITHUB_OUTPUT"
fi

echo "Governance outcome: $decision"
if [[ "$decision" == ERROR ]]; then
  exit 1
fi
