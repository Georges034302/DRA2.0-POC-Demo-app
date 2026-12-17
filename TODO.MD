# TODO — Phase 2 Azure Deployment (Dev Stage)

Scope: one-time Azure auth/infra bootstrap, then the seven evidence-producing
CI/CD stages (`USAGE.MD` stages 2–8 / `BROKER.MD` seven evidence domains)
against Azure. **Stops before Phase 3** — the Broker `review` job and
`promote` job are intentionally out of scope and are not covered by this list.

Order below is derived directly from `scripts/*.sh`: `build.sh` and
`deploy.sh` both hard-fail with "Run scripts/env-setup.sh first" if the
resource group is missing its tags, and `env-setup.sh`/the CI `azure/login`
steps require the OIDC identity `auth-setup.sh` creates — so auth-setup must
run before env-setup, and both must run before any pipeline stage.

## Steps

- [x] **1. Azure OIDC auth setup**
  - [x] Script: `scripts/auth-setup.sh` (reads `AZURE_RESOURCE_GROUP`, `AZURE_LOCATION` from `.env` — `cp .env.example .env` and fill them in first)
  - [x] Runs: `az login`, `gh auth login` (if needed), creates/reuses the `dra2-github-oidc` app registration + service principal, creates/syncs a federated credential scoped to this repo/branch, creates the resource group, grants `Contributor` on the subscription and `User Access Administrator` scoped to the resource group only
  - [x] Expected: Azure AD app registration and federated credential exist for this repo/branch
  - [x] Expected: resource group exists (untagged — `env-setup.sh` tags it next)
  - [x] Expected: GitHub secrets `AZURE_SUBSCRIPTION_ID`, `AZURE_TENANT_ID`, `AZURE_CLIENT_ID`, `AZURE_RESOURCE_GROUP` are set (`gh secret list` — names only, values aren't readable)

- [ ] **2. Azure infra provisioning**
  - [ ] Script: `scripts/env-setup.sh` (requires `AZURE_RESOURCE_GROUP`, `AZURE_LOCATION` env vars)
  - [ ] Runs: registers `Microsoft.App`/`Microsoft.OperationalInsights` providers, creates the resource group, Log Analytics workspace, Container Apps environment, and ACR (Basic SKU)
  - [ ] Expected: resource group exists and is tagged with `registryName`, `envName`, `logWorkspaceName`, `frontendAppBase`, `backendAppBase`, `databaseAppBase`, `location` (`az group show --query tags`)
  - [ ] Expected: GitHub secret `AZURE_RESOURCE_GROUP` is set (already pushed by `auth-setup.sh` in Step 1)

- [ ] **3. Test evidence**
  - [ ] Script: `scripts/post-test.sh`
  - [ ] CI job: `test`
  - [ ] Runs: DB, TASKS, and SECURITY pytest suites (`tests/post-commit`)
  - [ ] Expected: all suites pass (or failures/errors are captured, not silently dropped)
  - [ ] Expected: `temp/reports/test_report.md` generated with `Passed`, `Failed`, `Errors`, `Skipped`, `Total`, and `Score = (Passed / Total) x 100`

- [ ] **4. Build evidence**
  - [ ] Script: `scripts/build.sh --publish`
  - [ ] CI job: `build` (needs: test)
  - [ ] Runs: builds frontend/backend/database images and pushes them to ACR
  - [ ] Expected: frontend, backend, and database images each build and publish with a SHA256 digest
  - [ ] Expected: `temp/reports/build_report.md` generated with all three digests and `Score = 100.00` (any missing digest or build failure forces `0.00`)
  - [ ] Expected: `images.json` build manifest produced for downstream deploy/promote steps

- [ ] **5. Deployment evidence**
  - [ ] Script: `scripts/deploy.sh` (`STAGE=dev`)
  - [ ] CI job: `deploy-dev` (needs: build)
  - [ ] Runs: deploys the published image digests to the dev-stage Azure Container Apps (`*-dev`)
  - [ ] Expected: database, backend, and frontend container apps reach `provisioningState = Succeeded`
  - [ ] Expected: all three FQDNs resolve
  - [ ] Expected: `temp/reports/deployment_report.md` generated with `Score = 100.00` only when deployment succeeds and every digest matches

- [ ] **6. Health evidence**
  - [ ] Script: `scripts/post-deploy.sh` (`STAGE=dev`)
  - [ ] CI job: `verify-dev` (needs: deploy-dev)
  - [ ] Runs: probes the dev-stage frontend `/health` endpoint
  - [ ] Expected: frontend `/health` is externally reachable and reports healthy
  - [ ] Expected: backend/database are reported "Not directly probed" (internal-only ingress, not scored)
  - [ ] Expected: `temp/reports/health_report.md` (and `results.md`) generated with `Score = (Healthy required components / Total required components) x 100` (total = 1, frontend only)

- [ ] **7. Security evidence**
  - [ ] Script: `scripts/security-report.sh`
  - [ ] CI job: `security-evidence` (needs: test, runs in parallel once tests pass)
  - [ ] Runs: Ruff, detect-secrets, and pip-audit scans
  - [ ] Expected: findings categorized as CRITICAL / HIGH / MEDIUM / WARNING / INFO
  - [ ] Expected: `temp/reports/security_report.md` generated with `Score = 100.00 - (2.00 x WARNING count) - (1.00 x INFO count)`; any CRITICAL, HIGH, or MEDIUM finding forces `Score = 0.00`

- [ ] **8. Environment evidence**
  - [ ] Script: `scripts/environment-report.sh`
  - [ ] CI job: `environment-evidence` (needs: deploy-dev)
  - [ ] Runs: checks runtime, platform, OS, container status, and infrastructure configuration on the dev stage
  - [ ] Expected: required environment checks pass against dev-stage Container Apps
  - [ ] Expected: `temp/reports/environment_report.md` generated with `Score = (Passed required checks / Total required checks) x 100`

- [ ] **9. Availability evidence**
  - [ ] Script: `scripts/availability-report.sh`
  - [ ] CI job: `availability-evidence` (needs: deploy-dev)
  - [ ] Runs: probes dev-stage endpoint reachability, latency, error rate, and resilience
  - [ ] Expected: required availability probes succeed against the dev-stage frontend endpoint
  - [ ] Expected: `temp/reports/availability_report.md` generated with `Score = (Successful required probes / Total required probes) x 100`

## Dependency Order

```text
auth-setup ──► env-setup ──► test ──► build ──► deploy-dev ──► verify-dev (health)
                                                       │
                                                       ├──► environment-evidence
                                                       └──► availability-evidence
                                 test ──► security-evidence
```

## Out of Scope (do not implement here)

- `scripts/review.sh` / Broker invocation (`review` CI job) — Phase 3
- Production promotion (`scripts/deploy.sh STAGE=prod` / `promote` CI job) — Phase 3
- `scripts/cleanup.sh` — teardown only, not part of deployment

**See also:** [Broker Specification](docs/BROKER.MD) | [Quick Start](docs/USAGE.MD) | [Development Guide](docs/DEVELOPMENT.MD)
