# Glossary

| Term | Definition |
|------|-----------|
| AI-Broker | External governance engine evaluating evidence and authorizing promotion, returns PASS/FAIL/ERROR. Does not build or modify application code. |
| Broker | See AI-Broker. |
| Build manifest | JSON record linking commit SHA to image digests. Used for deployment without rebuilding. |
| CI/CD | Continuous integration and delivery: testing, building, and releasing. |
| Container Apps | Azure service hosting application containers. |
| CRUD | Create, read, update, delete operations. |
| Evidence | Seven Markdown reports in runner temporary storage: tests, build, deployment, security, environment, availability, and health. |
| Exit code | Numeric broker result consumed by CI/CD; not a severity. See outcomes below. |
| Fail closed | Block deployment if review fails or cannot complete. Errors never authorize deployment. |
| Finding | Model-generated recommendation, not a verified vulnerability. Results may vary. |
| GHCR | GitHub Container Registry hosting broker image. Pin `BROKER_IMAGE_DIGEST` to approved digest, never floating tags. |
| Image digest | Immutable container identifier (SHA256 hash). Ensures exact reviewed code runs in production. |
| Immutable deployment | Deploy the reviewed digest only; no rebuild after Broker PASS. |
| OIDC | OpenID Connect, used by GitHub Actions to authenticate to Azure. |
| POC | Proof of concept. Proprietary, not open to external contributions. |
| Pre-deployment review | Broker scans the evidence bundle after dev deployment and before production promotion. |
| Proprietary | Governed by license; public visibility grants no reuse rights. |
| Redaction | Pre-filter sensitive data (API keys, passwords, PII) before broker analysis. |
| Release governance | Policy-driven automated release gates using evidence review. |
| `request.json` | Evidence manifest sent to the Broker: `{mode, repository, commit, evidence: [filenames]}`. Written by `scripts/review.sh`. |
| `result.json` | Broker response: `{outcome, exit_code, summary, findings[], policy_version, metrics}`. |
| Secrets | Protected credentials (provider keys, tokens, passwords). Never commit or expose in evidence. |

## Policy Outcomes

| Outcome | Exit Code | Pre-Deploy | Post-Deploy |
|---------|-----------|-----------|------------|
| PASS | 0 | Promote only at confidence >=99.99 | Verification passes |
| FAIL | 10 | Block promotion | Block verification |
| ERROR | 30 | Block promotion; review could not complete | Block verification |