# Development Guide

## Project Focus

This POC demonstrates an evidence-driven release governance engine. The AI-Broker is the sole authority on promotion.

- Developer-triggered pre-commit security checks are the first security gate and stop rejected commits before CI.
- The pipeline dynamically produces evidence reports in GitHub Actions runner storage based on the Broker’s control structure.
- The current POC implements test, build, deployment, and health evidence. Additional evidence is introduced as its applicable policy, standards, and control domains are enabled.
- The Broker evaluates release evidence against applicable controls and organization policy. Its control structure and decision rules are defined in [AI-Broker Reference](./BROKER.MD).
- A Broker PASS at least 99.99% confidence promotes the exact SHA256 image digest already deployed to dev; no rebuild occurs.
- Any other result, or a confidence level below the 99.99% promotion threshold, blocks promotion and leaves production on its current digest. The threshold is calculated according to the policy defined in [AI-Broker Reference](./BROKER.MD).
- Promotion is fully automated; the development flow does not use a human approval gate.

**Application is intentionally minimal** — focus is on the governance pipeline, not features.

## Development Phases

| Phase | Focus | Deliverable |
|-------|-------|-------------|
| 1 | Minimal working app | <ul><li>`docker-compose up` works</li><li>CRUD operations functional</li></ul> |
| 1.1 | Developer security gate | <ul><li>Ruff, detect-secrets, and dependency-audit hooks run before commit</li><li>A failed gate blocks the commit and prevents CI submission</li></ul> |
| 2 | Azure infra + test/build/deploy (dev) | <ul><li>`env-setup.sh` — resource group, ACR, Container Apps env, Log Analytics</li><li>`auth-setup.sh` — OIDC + GitHub vars</li><li>CI stages produce test, build, deployment, and health evidence</li></ul> |
| 3 | AI-Broker review & promotion | <ul><li>`review.sh` sends the evidence bundle to the Broker</li><li>The Broker evaluates policy, standards, and controls</li><li>A PASS at the required confidence threshold promotes the same digest to prod</li><li>Every other outcome blocks promotion</li></ul> |
| 4 | Live Azure rollout | <ul><li>Exercise the full pipeline end-to-end against live Azure infrastructure</li><li>Verify one promoted run and one blocked run</li><li>Complete tests, lint/security checks, documentation, and demo rehearsal</li></ul> |

> For the technology stack and full repository layout, see [System Components](./ARCHITECTURE.MD#system-components) and [Repository Structure in ARCHITECTURE.MD](./ARCHITECTURE.MD#repository-structure).

## Success Criteria

### Phase 1
- [x] docker-compose up succeeds
- [x] Login with demo credentials works
- [x] CRUD operations work (create, read, update, delete)
- [x] Data persists across container restarts
- [x] Developer pre-commit hooks run Ruff, detect-secrets, and dependency auditing

### Phase 2
- [ ] Azure infra provisioned (`env-setup.sh`)
  - resource group, ACR, Container Apps environment, Log Analytics workspace
  - dev/prod app-name pairs generated and tagged on the resource group
- [ ] Azure OIDC secrets/vars configured (`auth-setup.sh`)
- [ ] CI/CD pipeline runs end-to-end
  - test (DB/TASKS/SECURITY) → build → deploy to dev stage
  - unconditional on successful tests/build, no gate yet
- [ ] The required seven evidence reports are produced in the GitHub Actions temporary runner storage

### Phase 3
- [ ] GHCR and AI provider secrets/vars configured in GitHub
- [ ] `review.sh` sends the required evidence bundle to the real AI-Broker container
  - see [AI-Broker Reference](./BROKER.MD) for the evidence/request schema
- [ ] Broker evaluates the evidence against applicable controls and organization policy and requires at least 99.99% confidence for PASS, as defined in [BROKER.MD](./BROKER.MD)
- [ ] Broker alone decides promotion; no human approval step
- [ ] Only `PASS` promotes the same digest to prod (`deploy.sh STAGE=prod`)
- [ ] Any other outcome blocks promotion, prod untouched

### Phase 4
- [ ] Full pipeline exercised end-to-end against live Azure dev/prod infra provisioned in Phase 2
- [ ] Promotion occurs only after the Broker returns PASS at the 99.99% confidence threshold
- [ ] Produces at least one real promoted run and one real blocked run
- [ ] All tests passing
- [ ] Linting and security checks passing
- [ ] Documentation complete
- [ ] Demo scenario documented

## References

- [Architecture & System Diagrams](./ARCHITECTURE.MD)
- [Broker Specification](./BROKER.MD)
- [Operations Guide](./OPERATIONS.MD)
- [Quick Start](./USAGE.MD)
- [Glossary](./GLOSSARY.MD)
