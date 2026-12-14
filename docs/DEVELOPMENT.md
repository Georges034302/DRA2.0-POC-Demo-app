# Development Guide

## Project Focus

This POC demonstrates an evidence-driven release governance engine. The AI-Broker is the sole authority on promotion.

- Evidence collection from CI/CD pipelines
  - Test results (`test_report.md`)
  - Build results (`build_report.md`)
  - Deployment results (`deployment_report.md`)
  - Environment/health checks (`results.md`)
- AI-Broker review of evidence
  - Policy-driven review: Broker's context prompt evaluates the collected evidence against defined rules
  - Calculation matrix: Broker scores findings (severity × category) into a confidence/risk score
  - Decision matrix (gatekeeper): Broker only authorizes promotion when its calculated confidence is ≥99.99% that no CRITICAL/HIGH/MEDIUM finding exists
- Promotion
  - Fully automated: a Broker PASS triggers `deploy.sh STAGE=prod` in the same CI/CD run — no manual trigger
  - Promotes the exact image digest (SHA256) already deployed to dev and reviewed — never a new build
  - Anything other than a confident PASS blocks promotion — prod stays on its current digest

**Application is intentionally minimal** — focus is on the governance pipeline, not features.

## Development Phases

| Phase | Focus | Deliverable |
|-------|-------|-------------|
| 1 | Minimal working app | <ul><li>`docker-compose up` works</li><li>CRUD operations functional</li></ul> |
| 2 | Azure infra + test/build/deploy (dev) | <ul><li>`env-setup.sh` — resource group, ACR, Container Apps env, Log Analytics</li><li>`auth-setup.sh` — OIDC + GitHub vars</li><li>`post-test.sh` / `build.sh` / `deploy.sh STAGE=dev` — each produces a report</li></ul> |
| 3 | AI-Broker review & promotion | <ul><li>`review.sh` sends all 4 reports to the Broker</li><li>Broker alone decides promotion</li><li>Only a confident `PASS` (≥99.99% confidence) promotes the same digest to prod via `deploy.sh STAGE=prod`</li><li>Any other outcome blocks promotion, prod untouched</li></ul> |
| 4 | Live Azure rollout | <ul><li>Exercise the full pipeline end-to-end against live Azure infra from Phase 2</li><li>Promotion only occurs at the Broker's 99.99% confidence threshold</li><li>Produces at least one real promoted run and one real blocked run</li><li>Tests/lint/security green, docs finalized, demo rehearsed</li></ul> |

> For the technology stack and full repository layout, see [System Components](./architecture.md#system-components) and [Repository Structure in architecture.md](./architecture.md#repository-structure).

## Success Criteria

### Phase 1
- [x] docker-compose up succeeds
- [x] Login with demo credentials works
- [x] CRUD operations work (create, read, update, delete)
- [x] Data persists across container restarts

### Phase 2
- [ ] Azure infra provisioned (`env-setup.sh`)
  - resource group, ACR, Container Apps environment, Log Analytics workspace
  - dev/prod app-name pairs generated and tagged on the resource group
- [ ] Azure OIDC secrets/vars configured (`auth-setup.sh`)
- [ ] CI/CD pipeline runs end-to-end
  - test (DB/TASKS/SECURITY) → build → deploy to dev stage
  - unconditional on successful tests/build, no gate yet
- [ ] Each stage produces its Markdown report in `temp/reports/`

### Phase 3
- [ ] GHCR and AI provider secrets/vars configured in GitHub
- [ ] `review.sh` sends all 4 reports to the real AI-Broker container
  - see [AI-Broker Reference](./broker.md) for the evidence/request schema
- [ ] Broker calculates a confidence score against its policy (CRITICAL/HIGH/MEDIUM findings)
- [ ] Broker alone decides promotion — no human approval step
- [ ] Only a `PASS` at ≥99.99% confidence promotes the same digest to prod (`deploy.sh STAGE=prod`)
- [ ] Any other outcome blocks promotion, prod untouched

### Phase 4
- [ ] Full pipeline exercised end-to-end against live Azure dev/prod infra provisioned in Phase 2
- [ ] Promotion only occurs at the Broker's 99.99% confidence threshold
- [ ] Produces at least one real promoted run and one real blocked run
- [ ] All tests passing
- [ ] Linting and security checks passing
- [ ] Documentation complete
- [ ] Demo scenario documented

## References

- [Architecture & System Diagrams](./architecture.md)
- [Broker Specification](./broker.md)
- [Operations Guide](./operations.md)
- [Quick Start](./USAGE.MD)
- [Glossary](./glossary.md)
