# Quick Start

**License:** Proprietary. Prior written permission required.

**Run from:** Repository root.

## Local Setup

**Prerequisites:** Docker Engine and Docker Compose.

**Steps:**
```sh
cp .env.example .env
# Edit .env: set DEMO_USERNAME, DEMO_PASSWORD, SECRET_KEY, INTERNAL_API_TOKEN

docker compose up --build

# Verify (in another terminal):
curl -X POST http://localhost:5000/api/auth/login \
  -H "Content-Type: application/json" \
  -d '{"username":"demo","password":"password123"}'
```

**Access:** http://localhost:8080

**Stop:** `docker compose down` (keep data) or `docker compose down -v` (delete data)

## Testing

**Prerequisites:** Python 3.12, pytest.

**Virtual environment (recommended, isolates deps from your global Python):**
```sh
python3 -m venv .venv
source .venv/bin/activate
```

```sh
pip install -r backend/requirements.txt -r database/requirements.txt pytest

pytest tests/post-commit -v
bash -n scripts/*.sh
bash scripts/build.sh
```

**Pre-commit hooks (local, lint/secrets/dependency gates):**
```sh
pip install pre-commit
pre-commit install
# Runs automatically on every `git commit`; to run manually:
pre-commit run --all-files
```

The pre-commit gate is the first security gate: it checks lint, secret exposure, and dependency vulnerabilities before a commit is created. A failed gate prevents the commit from entering CI.

## CI/CD Release Workflow

**Dispatch:** Manual only via GitHub Actions UI (no automatic runs on main).

**Current POC stages:**
1. Developer gate: pre-commit lint, secret scanning, and dependency audit; failure blocks the commit
2. Test: DB/TASKS/SECURITY suites (`scripts/post-test.sh`) → `test_report.md`
3. Build images, push to ACR (`scripts/build.sh`) → `build_report.md`
4. Deploy to dev stage (`scripts/deploy.sh STAGE=dev`) → `deployment_report.md`
5. Collect health evidence on dev stage (`scripts/post-deploy.sh STAGE=dev`) → `health_report.md`
6. Security evidence, runs in parallel once tests pass (`scripts/security-report.sh`) → `security_report.md`
7. Environment evidence, runs once dev is deployed (`scripts/environment-report.sh`) → `environment_report.md`
8. Availability evidence, runs once dev is deployed (`scripts/availability-report.sh`) → `availability_report.md`
9. Broker review — evaluates the required seven-report evidence bundle (`scripts/review.sh`)
10. CI/CD redeploys the same digest to the prod stage (`scripts/deploy.sh STAGE=prod`) only on Broker PASS at 99.99% confidence

All seven evidence reports (tests, build, deployment, security, environment, availability, health) are already produced by the pipeline above; see [Broker Specification](./BROKER.MD) for report formats and the scoring/confidence contract.

**Outcomes:**
- `PASS` (0): Promote dev digest to prod at 99.99% confidence
- `FAIL` (10): Reject; prod untouched
- `ERROR` (30): Reject; prod untouched

## Important Notes

- Never commit `.env`
- Never include secrets in evidence
- Data does not persist across container restarts in Azure (configure volume for production)
- Broker is external; does not build, deploy, rollback, or monitor
- Results are findings, not verified vulnerabilities

[Docs Index](INDEX.MD)