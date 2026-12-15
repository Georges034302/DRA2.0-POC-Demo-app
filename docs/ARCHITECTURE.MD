# Architecture: Release Governance Pipeline

This document describes the governance pipeline architecture and how the Broker controls release decisions.

## Overview

The POC demonstrates a release governance system where a Broker (policy engine) controls promotion to production by:
1. **Testing** application functionality and security (DB, TASKS, SECURITY suites)
2. **Building** container images and publishing them to ACR by immutable digest
3. **Deploying** to a dev-stage Azure Container Apps environment
4. **Collecting evidence** from test, build, deployment, security, environment, availability, and health reports
5. **Evaluating policies** against that evidence (AI-Broker)
6. **Making deterministic decisions** (PASS, FAIL, or ERROR)
7. **Promoting** the same approved digest to production on PASS at 99.99% confidence

## System Architecture

```mermaid
graph TB
    subgraph Client["Client"]
        Browser["🌐 Browser"]
    end
    
    subgraph App["Azure Container Apps (dev or prod)"]
        FE["Frontend<br/>Nginx"]
        API["Backend<br/>Flask API"]
        DB["Database<br/>Flask + SQLite"]
    end
    
    subgraph Pipeline["CI/CD Pipeline (ci-cd.yml)"]
        Test["Test<br/>DB / TASKS / SECURITY"]
        Build["Build<br/>ACR Push"]
        DeployDev["Deploy (dev)"]
        VerifyDev["Post-Deploy (dev)"]
        Security["Security<br/>Evidence"]
        Environment["Environment<br/>Evidence"]
        Availability["Availability<br/>Evidence"]
        Broker["AI-Broker<br/>Review"]
        Evidence["Seven Evidence<br/>Reports"]
        Scores["Domain Scores<br/>0.00–100.00"]
        Confidence["Confidence<br/>Arithmetic Mean"]
        Promote["Promote (prod)"]
        Reject["FAIL / ERROR<br/>Production Unchanged"]
    end
    
    Browser -->|HTTP/80| FE
    FE -->|Proxy /api<br/>http:5000| API
    API -->|HTTP :5001<br/>Internal token| DB
    
    Test --> Build --> DeployDev --> VerifyDev
    Test --> Evidence
    Build --> Evidence
    DeployDev --> Evidence
    Test --> Security
    DeployDev --> Environment
    DeployDev --> Availability
    VerifyDev --> Evidence
    Security --> Evidence
    Environment --> Evidence
    Availability --> Evidence
    Evidence --> Broker
    Broker --> Scores
    Scores --> Confidence
    Confidence -->|PASS >=99.99%| Promote
    Confidence -->|FAIL / ERROR| Reject
    DeployDev -.->|deploys| App
    Promote -.->|promotes same digest| App
    
    style Browser fill:#4A90E2,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style FE fill:#7B68EE,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style API fill:#50C878,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style DB fill:#FF9800,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style Test fill:#E74C3C,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style Build fill:#E74C3C,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style DeployDev fill:#16A085,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style VerifyDev fill:#16A085,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style Security fill:#E74C3C,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style Environment fill:#16A085,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style Availability fill:#16A085,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style Broker fill:#9B59B6,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style Evidence fill:#9B59B6,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style Scores fill:#34495E,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style Confidence fill:#34495E,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style Promote fill:#27AE60,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style Reject fill:#E74C3C,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
```

**Three-Container Application (deployed twice: dev stage, then promoted to prod stage):**
1. **Frontend** (Nginx): Reverse proxy, serves static HTML/CSS/JS, routes `/api/*` to backend
2. **Backend** (Flask): REST API with authentication, proxies task operations to database
3. **Database** (Flask + SQLite): CRUD API that manages task storage

**Networking:** Docker bridge network enables cross-container communication via service DNS. Ports: frontend 8080→80, backend 5000, database 5001. Health checks on `/health` endpoint.

**Azure dev/prod staging:** One resource group, one Container Apps environment, one ACR, and one Log Analytics workspace are shared; each service gets a `<base>-dev` and `<base>-prod` Container App pair (6 apps total). The Broker's decision controls whether a build is ever promoted from dev to prod — see [Release Governance Flow](#release-governance-flow) below.

## Release Governance Flow

```mermaid
graph LR
    A["🧪 Test<br/>DB/TASKS/SECURITY"] --> B["🔨 Build & Publish"]
    B --> C["🚀 Deploy (dev)"]
    C --> D["🩺 Health Evidence"]
    A --> I["🛡️ Security Evidence"]
    C --> J["⚙️ Environment Evidence"]
    C --> K["📡 Availability Evidence"]
    D --> E["🔍 AI-Broker Review"]
    I --> E
    J --> E
    K --> E
    E -->|confidence| F{"PASS >=99.99%"}
    F -->|YES| G["✅ Promote to Prod"]
    F -->|NO| H["❌ Reject"]
    
    style A fill:#E74C3C,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style B fill:#E74C3C,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style C fill:#16A085,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style D fill:#16A085,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style I fill:#E74C3C,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style J fill:#16A085,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style K fill:#16A085,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style E fill:#9B59B6,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style F fill:#34495E,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style G fill:#27AE60,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style H fill:#E67E22,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
```

Promotion outcomes are defined in [Broker Specification](./BROKER.MD): PASS promotes the reviewed digest at 99.99% confidence; FAIL and ERROR leave production unchanged.

## Evidence Collection

Evidence is collected in GitHub Actions temporary runner storage and supplied to the Broker as seven required Markdown reports: test, build, deployment, security, environment, availability, and health. Report names, fields, and score contracts are defined in [Broker Specification](./BROKER.MD).

## Immutable Deployment Principle

Deployment uses the exact SHA256 image digest approved by the Broker and deployed to dev—never rebuilt. The same digest and Broker decision remain linked to the seven evidence reports.


## System Components

### Frontend Service (Nginx)
- **Role**: Reverse proxy, static file serving, request routing
- **Port**: 80
- **Serves**:
  - Static assets: CSS (`style.css`), JavaScript (`app.js`)
  - Static HTML pages: login and dashboard
- **Proxies to**: Backend Flask API at `BACKEND_URL` (defaults to `http://backend:5000`, the docker-compose service DNS name; Azure deployments inject the backend Container App's internal FQDN). Rendered into `nginx.conf` at container start via nginx's built-in envsubst templating.
- **Features**:
  - Gzip compression
  - Security headers (X-Frame-Options, X-Content-Type-Options)
  - Short-lived cache control for static assets
  - Health check endpoint (`/health`)

### Backend Service (Flask)
- **Role**: REST API, authentication, forwards task operations to the database service
- **Port**: 5000
- **Endpoints**:
  - `GET /health` — Health status
  - `POST /api/auth/login` — Checks `DEMO_USERNAME` / `DEMO_PASSWORD` and returns a signed token (valid 8 hours)
  - `GET /api/tasks` — List tasks
  - `POST /api/tasks` — Create task
  - `GET /api/tasks/<id>` — Get single task
  - `PATCH /api/tasks/<id>` — Update task
  - `DELETE /api/tasks/<id>` — Delete task
- **Features**:
  - Task routes require `Authorization: Bearer <token>`; tokens are signed with `SECRET_KEY`
  - Refuses to start unless `SECRET_KEY`, `INTERNAL_API_TOKEN`, `DEMO_USERNAME` and `DEMO_PASSWORD` are set
  - No direct database access: task requests go to the database service (`DATABASE_SERVICE_URL`, default `http://localhost:5001`)
  - Returns `502` when the database service is unreachable or rejects the internal token

### Database Service (Flask + SQLite)
- **Role**: Owns the data; offers CRUD APIs for the backend
- **Port**: 5001
- **Files**:
  - `init-db.py` — creates the schema and loads initial data (only into an empty table); run on container start
  - `app.py` — CRUD API
- **Endpoints**:
  - `GET /health` — Health status
  - `GET /api/tasks` — List tasks
  - `POST /api/tasks` — Create task
  - `GET /api/tasks/<id>` — Get single task
  - `PATCH /api/tasks/<id>` — Update task
  - `DELETE /api/tasks/<id>` — Delete task
- **Security**: `/api/*` requires the `X-Internal-Token` header matching `INTERNAL_API_TOKEN`
- **Location**: `/data/tasks.db` (Docker volume: `sqlite_data`)
- **Future**: Migrate to PostgreSQL for production

### Application Models
- **Task**:
  - `id` (integer, primary key)
  - `title` (string, 1-200 chars, required)
  - `description` (text, optional, up to 2000 chars)
  - `priority` (enum: low, medium, high; default medium)
  - `status` (enum: todo, in_progress, done; default todo)
  - `created_at` (datetime, auto-set)
  - `updated_at` (datetime, auto-update)

## Repository Structure

```
DRA2.0-POC-Demo-app/
├── frontend/
│   ├── Dockerfile                 # Nginx image build
│   ├── nginx.conf.template        # Reverse proxy + static serving config (envsubst renders ${BACKEND_URL})
│   ├── static/                    # css/, js/ — stylesheet and client-side app logic
│   └── templates/                 # login.html, dashboard.html — served HTML pages
├── backend/
│   ├── Dockerfile                 # Flask API image build
│   ├── app.py                     # Flask app: auth + task routes, proxies to database service
│   └── requirements.txt           # Python dependencies
├── database/
│   ├── Dockerfile                 # Flask CRUD API image build
│   ├── app.py                     # CRUD API over SQLite
│   ├── init-db.py                 # Creates schema, seeds initial data on container start
│   └── requirements.txt           # Python dependencies
├── tests/
│   ├── pre-commit/                # Local git-hook checks (not run in CI)
│   │   ├── test_ruff_scan.py       # Lint gate
│   │   ├── test_secrets_scan.py    # detect-secrets gate
│   │   └── test_dependency_audit.py # pip-audit gate
│   └── post-commit/                # App functionality tests (scripts/post-test.sh)
│       ├── test_database.py        # Database service CRUD tests
│       ├── test_tasks.py           # Backend API functional tests
│       └── test_security.py        # Auth/token security tests (both services)
├── docs/
│   ├── ARCHITECTURE.MD            # This file: system, repo, and governance architecture
│   ├── CONTRIBUTING.MD            # Contribution policy (closed to external contributions)
│   ├── DEVELOPMENT.MD             # Local development guide
│   ├── BROKER.MD                  # AI-Broker reference (policy engine, decisions)
│   ├── OPERATIONS.MD              # Deployment and operations workflow
│   ├── USAGE.MD                   # Quick start instructions
│   ├── GLOSSARY.MD                # Term definitions
│   └── INDEX.MD                   # Documentation index
├── scripts/
│   ├── auth-setup.sh               # One-time: Azure OIDC app reg + federated credential + gh variables
│   ├── env-setup.sh                # Provisions RG, ACR, Container Apps env, Log Analytics workspace
│   ├── post-test.sh                # Runs DB/TASKS/SECURITY suites, writes test_report.md
│   ├── build.sh                    # Builds + pushes images, writes images.json + build_report.md
│   ├── deploy.sh                   # Deploys digest to dev or prod stage, writes deployment_report.md
│   ├── post-deploy.sh              # Collects stage health evidence, writes health_report.md
│   ├── review.sh                   # Sends all 7 reports to the Broker, emits the decision
│   ├── security-report.sh          # Produces security_report.md from security and audit evidence
│   ├── environment-report.sh       # Produces environment_report.md from Azure Container Apps status
│   ├── availability-report.sh      # Produces availability_report.md from endpoint probes
│   └── cleanup.sh                  # Deletes the Azure resource group (guarded by confirmation)
├── .github/
│   └── workflows/
│       └── ci-cd.yml                # test → build → deploy(dev) → evidence → review → promote(prod)
├── .pre-commit-config.yaml          # Wires tests/pre-commit/ into git's pre-commit hook
├── docker-compose.yml              # 3-container orchestration config
├── README.MD                       # Project overview and quick start
├── LICENSE                         # Proprietary license terms
├── .env.example                    # Environment variables template
├── .gitignore                      # Git ignore rules
└── .git/                           # Git repository history
```

**Key Directories:**
- **frontend/**: Nginx reverse proxy + static assets + templates
- **backend/**: Flask API (calls the database service)
- **database/**: Flask CRUD API over SQLite (`init-db.py` seeds schema/data on start)
- **tests/**: `pre-commit/` (local lint/secrets/dependency gates) and `post-commit/` (DB/TASKS/SECURITY app tests, run in CI)
- **docs/**: Documentation hub (architecture, guides, reference)
- **scripts/**: Azure auth/env setup, test/build/deploy/evidence/review/cleanup automation
- **.github/workflows/**: Single CI/CD pipeline covering test through prod promotion

## Integration Points

- **GitHub Actions**: Orchestrates test → build → deploy(dev) → health/security/environment/availability evidence → review → promote(prod)
- **Broker container**: Stateless, pulled by digest from GHCR; reads 7 reports, calculates confidence, returns exit code
- **Docker Registry (ACR)**: Stores images; both dev and prod deploys reference the exact same digest
- **Azure Container Apps**: Dev/prod app pairs per service, sharing one environment/ACR/RG

## Testing Strategy

- **Pre-commit security gate** (`tests/pre-commit/`, developer-triggered locally): Ruff lint, detect-secrets scan, and pip-audit dependency scan; failure blocks the commit before CI starts
- **Pre-commit evidence**: This gate is not captured in the GitHub Actions runner or submitted to the Broker; its successful execution is enforced by the developer and repository workflow, while CI repeats independent post-commit validation
- **Post-commit** (`tests/post-commit/`, CI via `scripts/post-test.sh`): DB suite (database CRUD), TASKS suite (backend functional), SECURITY suite (auth/token enforcement across both services)
- **End-to-end**: Full pipeline exercised against live Azure dev/prod infra, Broker integration

## Security Considerations

- **Evidence integrity**: Evidence collected in CI/CD (trusted) pipeline; cannot be forged in production
- **No hardcoded credentials**: All secrets in environment variables or GitHub Secrets
- **Policy as code**: Policies should be version-controlled and auditable
- **Audit trail**: Every decision logged with evidence payload, timestamp, decision, and rationale
