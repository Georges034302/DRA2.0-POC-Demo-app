# Operations Guide

## Deployment Workflow

**Dev/Prod Staging:** Every release deploys to a dev-stage Azure Container App first. The Broker evaluates the required evidence reports and decides whether promotion is authorized. CI/CD promotes the same digest to prod only on PASS at 99.99% confidence; FAIL or ERROR leaves production unchanged. See [Development Guide](DEVELOPMENT.MD).

**Immutable Digests:** Images published with SHA256 digests; the Broker decides promotion at the 99.99% confidence threshold; CI/CD promotes the exact same digest to prod — no rebuild.

**Release Trigger:** Manual dispatch via GitHub Actions UI (no automatic runs on main).

## Security

**Secrets:** Store all credentials in GitHub Actions protected secrets; never commit `.env` files or embed keys in source.

**Developer Security Gate:** Pre-commit runs Ruff linting, detect-secrets scanning, and pip-audit dependency checks on the developer workstation. Failure prevents the commit and stops that change from entering the CI/CD pipeline. This gate is not an AI-Broker evidence report because it is local and not captured by GitHub Actions.

**CI Security Validation:** CI repeats independent security checks and produces release evidence for the security report and test report. These CI results remain authoritative for Broker review.

**Evidence Redaction:** Remove API keys, tokens, passwords, database credentials, SSH keys, and personal data before Broker invocation. Automatic masking is secondary and must not replace report pre-filtering.

**Broker Image:** Pin to approved GHCR digest (SHA256); never use floating tags. GHCR token must have `read:packages` access only.

## Setup & Prerequisites

**Required Tools:**
```sh
docker --version        # Docker Engine
docker compose --version
python --version        # Python 3.12+
jq --version             # JSON parsing in deploy/review scripts
az --version             # Azure CLI (deploy/review scripts)
git --version
```

**Environment Variables:**

| Variable | Example | Purpose |
|----------|---------|---------|
| `DEMO_USERNAME` | `demo` | Login username |
| `DEMO_PASSWORD` | `password123` | Login password |
| `SECRET_KEY` | (random 32+ char) | Backend token signing key |
| `INTERNAL_API_TOKEN` | (random 32+ char) | Database authentication token |

## Installation & Running Locally

**Clone and setup:**
```sh
git clone https://github.com/Georges034302/DRA2.0-POC-Demo-app.git
cd DRA2.0-POC-Demo-app
cp .env.example .env
# Edit .env with credentials above
```

**Install dependencies:**
```sh
pip install -r backend/requirements.txt
pip install -r database/requirements.txt
pip install pytest pre-commit
pre-commit install
```

**Run locally:**
```sh
docker compose up --build

# In another terminal, verify:
curl -X POST http://localhost:5000/api/auth/login \
  -H "Content-Type: application/json" \
  -d '{"username":"demo","password":"password123"}'
```

**Homepage:**
```
http://localhost:8080
```

**Stop services:**
```sh
docker compose down       # Keeps data
docker compose down -v    # Deletes all data
```

## Testing & Validation

**Run all tests (DB, TASKS, SECURITY suites):**
```sh
pytest tests/post-commit -v
```

**Run pre-commit gates (ruff, detect-secrets, pip-audit):**
```sh
pre-commit run --all-files
```

Pre-commit is the developer-triggered first security gate. It is not collected as Broker evidence and does not replace CI security validation.

**Lint shell scripts:**
```sh
bash -n scripts/*.sh
```

**Build images:**
```sh
bash scripts/build.sh
```

**View logs:**
```sh
docker compose logs -f frontend
docker compose logs -f backend
docker compose logs -f database
```

## Troubleshooting

**Application won't start:**
```sh
docker ps                              # Check daemon
docker compose up --build --force-recreate
docker compose logs --tail=100
```

**Port conflict:**
```sh
lsof -i :8080
lsof -i :5000
lsof -i :5001
```

**Broker returns ERROR (exit 30):**
- Verify reports exist in the GitHub Actions runner temporary storage
- Check all required reports are present, valid UTF-8 Markdown, and within the configured size limit
- Report names and score contracts are defined in [Broker Specification](./BROKER.MD)
- Verify broker image digest exists and is accessible
- Check API quotas in provider dashboards

**Data lost after container restart:**
This is expected; SQLite is ephemeral. Configure Docker volume for persistence:
```yaml
services:
  database:
    volumes:
      - db_data:/app/data
volumes:
  db_data:
```

## Performance

- Build & publish: 5-10 min
- Tests: 2-3 min
- Deploy (dev): 2-5 min
- Broker invocation: 2-5 min (provider-dependent)
- Promote (prod): 2-5 min
- **Total pipeline:** ~15-35 min per release

## References

[Architecture](./ARCHITECTURE.MD) | [Broker Spec](./BROKER.MD) | [Quick Start](./USAGE.MD) | [Index](./INDEX.MD)
