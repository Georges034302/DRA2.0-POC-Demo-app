# Documentation Index

DRA 2.0 POC — Release Governance Demo

**Status:** Proprietary. Prior written permission required for any use.

## Quick Navigation

| Document | Purpose |
|----------|---------|
| [Quick Start](USAGE.MD) | Local setup, testing, CI/CD workflow |
| [Development Guide](DEVELOPMENT.MD) | Implementation phases, success criteria |
| [Architecture](ARCHITECTURE.MD) | System design, broker flow, exit codes |
| [Operations](OPERATIONS.MD) | Setup, deployment, troubleshooting |
| [Broker Spec](BROKER.MD) | Evidence reports, scoring, policy, and results |
| [Glossary](GLOSSARY.MD) | Terminology reference |

## Common Tasks

**Get running:** [Quick Start > Local Setup](USAGE.MD#local-setup)

**Understand the system:** [Architecture](ARCHITECTURE.MD) | [Broker Spec](BROKER.MD)

**Deploy:** [Operations > Setup & Prerequisites](OPERATIONS.MD#setup--prerequisites)

**Troubleshoot:** [Operations > Troubleshooting](OPERATIONS.MD#troubleshooting)

**Find a term:** [GLOSSARY.MD](GLOSSARY.MD)

## Key Concepts

**Release Governance:** Automated release gates using evidence review and a 99.99% PASS threshold.

**Broker:** External governance engine evaluating seven evidence domains and returning PASS, FAIL, or ERROR.

**Immutable Digests:** Images reviewed by SHA256 digest; deployment uses exact reviewed digest (no rebuild).

**Pre-Deployment Review:** Evaluates the evidence bundle after dev deployment and before production promotion.

**Evidence Redaction:** Remove API keys, credentials, and PII before broker analysis.

**Dev/Prod Staging:** Every release deploys to dev first; the Broker reviews it before deciding whether to promote the same digest to prod. See [Development Guide](DEVELOPMENT.MD).

## Repository Structure

```
frontend/             # Nginx reverse proxy, static UI
backend/              # Flask REST API
database/             # CRUD API, SQLite
tests/                # pre-commit/ (lint/secrets/audit) + post-commit/ (DB/TASKS/SECURITY)
scripts/               # auth/env setup, post-test, build, deploy, post-deploy, review, cleanup
.github/workflows/    # ci-cd.yml (single pipeline: test → build → deploy → review → promote)
docs/                 # Documentation (you are here)
docker-compose.yml    # Local three-container application stack
.env.example          # Environment variable template
.pre-commit-config.yaml # Pre-commit hook configuration
README.MD             # Project overview
LICENSE               # Proprietary license
```

## Important Notes

- **Not for Production:** POC only
- **Data Persistence:** Not configured in deployments; configure volume for production
- **Broker External:** Maintained separately; does not build, deploy, or rollback
- **Results:** Findings, not verified vulnerabilities
- **Credentials:** Never commit `.env` or include in evidence

---

**License:** Proprietary. See [LICENSE](../LICENSE).

© 2026 Dr. Georges Bou Ghantous
