# TODO — Phase 2 Azure Deployment (Dev Stage)

Scope: run the pipeline through the seven evidence-producing CI/CD stages
(`USAGE.MD` stages 2–8 / `BROKER.MD` seven evidence domains) against Azure.
**Stops before Phase 3** — the Broker `review` job and `promote` job are
intentionally out of scope and are not covered by this list.

Prerequisite (not counted among the 7 steps): Azure OIDC auth
(`scripts/auth-setup.sh`) and infra provisioning (`scripts/env-setup.sh`)
plus the related GitHub secrets/variables must already be configured.

## Steps

- [ ] **1. Test evidence**
  - [ ] Script: `scripts/post-test.sh`
  - [ ] CI job: `test`
  - [ ] Runs: DB, TASKS, and SECURITY pytest suites (`tests/post-commit`)
  - [ ] Expected: all suites pass (or failures/errors are captured, not silently dropped)
  - [ ] Expected: `temp/reports/test_report.md` generated with `Passed`, `Failed`, `Errors`, `Skipped`, `Total`, and `Score = (Passed / Total) x 100`

- [ ] **2. Build evidence**
  - [ ] Script: `scripts/build.sh --publish`
  - [ ] CI job: `build` (needs: test)
  - [ ] Runs: builds frontend/backend/database images and pushes them to ACR
  - [ ] Expected: frontend, backend, and database images each build and publish with a SHA256 digest
  - [ ] Expected: `temp/reports/build_report.md` generated with all three digests and `Score = 100.00` (any missing digest or build failure forces `0.00`)
  - [ ] Expected: `images.json` build manifest produced for downstream deploy/promote steps

- [ ] **3. Deployment evidence**
  - [ ] Script: `scripts/deploy.sh` (`STAGE=dev`)
  - [ ] CI job: `deploy-dev` (needs: build)
  - [ ] Runs: deploys the published image digests to the dev-stage Azure Container Apps (`*-dev`)
  - [ ] Expected: database, backend, and frontend container apps reach `provisioningState = Succeeded`
  - [ ] Expected: all three FQDNs resolve
  - [ ] Expected: `temp/reports/deployment_report.md` generated with `Score = 100.00` only when deployment succeeds and every digest matches

- [ ] **4. Health evidence**
  - [ ] Script: `scripts/post-deploy.sh` (`STAGE=dev`)
  - [ ] CI job: `verify-dev` (needs: deploy-dev)
  - [ ] Runs: probes the dev-stage frontend `/health` endpoint
  - [ ] Expected: frontend `/health` is externally reachable and reports healthy
  - [ ] Expected: backend/database are reported "Not directly probed" (internal-only ingress, not scored)
  - [ ] Expected: `temp/reports/health_report.md` (and `results.md`) generated with `Score = (Healthy required components / Total required components) x 100` (total = 1, frontend only)

- [ ] **5. Security evidence**
  - [ ] Script: `scripts/security-report.sh`
  - [ ] CI job: `security-evidence` (needs: test, runs in parallel once tests pass)
  - [ ] Runs: Ruff, detect-secrets, and pip-audit scans
  - [ ] Expected: findings categorized as CRITICAL / HIGH / MEDIUM / WARNING / INFO
  - [ ] Expected: `temp/reports/security_report.md` generated with `Score = 100.00 - (2.00 x WARNING count) - (1.00 x INFO count)`; any CRITICAL, HIGH, or MEDIUM finding forces `Score = 0.00`

- [ ] **6. Environment evidence**
  - [ ] Script: `scripts/environment-report.sh`
  - [ ] CI job: `environment-evidence` (needs: deploy-dev)
  - [ ] Runs: checks runtime, platform, OS, container status, and infrastructure configuration on the dev stage
  - [ ] Expected: required environment checks pass against dev-stage Container Apps
  - [ ] Expected: `temp/reports/environment_report.md` generated with `Score = (Passed required checks / Total required checks) x 100`

- [ ] **7. Availability evidence**
  - [ ] Script: `scripts/availability-report.sh`
  - [ ] CI job: `availability-evidence` (needs: deploy-dev)
  - [ ] Runs: probes dev-stage endpoint reachability, latency, error rate, and resilience
  - [ ] Expected: required availability probes succeed against the dev-stage frontend endpoint
  - [ ] Expected: `temp/reports/availability_report.md` generated with `Score = (Successful required probes / Total required probes) x 100`

## Dependency Order

```text
test ──► build ──► deploy-dev ──► verify-dev (health)
                         │
                         ├──► environment-evidence
                         └──► availability-evidence
test ──► security-evidence
```

## Out of Scope (Phase 3 — do not implement here)

- `scripts/review.sh` / Broker invocation (`review` CI job)
- Production promotion (`scripts/deploy.sh STAGE=prod` / `promote` CI job)

**See also:** [Broker Specification](docs/BROKER.MD) | [Quick Start](docs/USAGE.MD) | [Development Guide](docs/DEVELOPMENT.MD)
