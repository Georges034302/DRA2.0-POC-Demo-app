# DRA 2.0 — Release Governance with AI Policy Engine

Demonstrates policy-driven release gates using AI evidence analysis.

**Status:** Proprietary POC. Prior written permission required.

## Overview

**What It Proves:**
- AI policy engine (Broker) reviews seven evidence domains
- Evidence-based decisions pass or block releases
- PASS requires 99.99% confidence
- Deployed code matches exactly what was reviewed (by digest)

**Key Principles:**
- Immutable deployments by SHA256 digest
- Evidence-driven decisions (no guessing)
- Fail closed (errors block, never authorize)
- No human approval gate

## AI Policy Engine Workflow

```mermaid
flowchart LR
    A["Test, Build<br/>Deploy Dev"]
    B["Seven Evidence<br/>Reports"]
    C["AI Broker<br/>Score & Decide"]
    D{{"Confidence<br/>PASS >=99.99%"}}
    F["CI/CD<br/>Promote Same Digest"]
    
    A --> B
    B --> C
    C --> D
    D -->|PASS| F
    D -->|FAIL / ERROR| X["Reject<br/>Prod Unchanged"]
    
    style A fill:#4A90E2,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style B fill:#16A085,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style C fill:#9B59B6,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style D fill:#34495E,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style F fill:#27AE60,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
    style X fill:#C0392B,stroke:#000,stroke-width:2px,color:#fff,font-size:18px
```

## The Application

Task tracker: minimal app to verify governance pipeline works with real code.

- **Frontend:** Nginx (login, dashboard)
- **Backend:** Flask REST API (authentication, task CRUD)
- **Database:** CRUD API over SQLite
- **UI:** Plain HTML, no framework

**Run Locally:**
```sh
cp .env.example .env
docker compose up --build
open http://localhost:8080
```

## Key Design Decisions

| Aspect | Decision | Reason |
|--------|----------|--------|
| **App** | Minimal (tasks only) | Focus on governance, not features |
| **Deployment** | By digest (SHA256) | Ensures exact reviewed code runs |
| **Policy** | AI + organization controls | Automates evidence evaluation and promotion decisions |
| **Human Gate** | None | Broker and CI/CD control promotion |
| **Dev/Prod Staging** | Deploy to dev, promote on PASS >=99.99% | Broker decides; CI/CD performs promotion |
| **Scope** | POC only | Not production-ready; demonstrates concept |

## Documentation

Complete guides and references for setup, deployment, and operations.

- **[Quick Start](docs/USAGE.MD)** — Local setup, testing, CI/CD workflow
- **[Architecture](docs/ARCHITECTURE.MD)** — System design, broker flow, policy outcomes
- **[Broker Spec](docs/BROKER.MD)** — Policy evaluation, evidence format, results
- **[Operations](docs/OPERATIONS.MD)** — Setup, deployment, troubleshooting
- **[Index](docs/INDEX.MD)** — Complete documentation navigation

## License

**Proprietary.** Prior written permission required. See [LICENSE](LICENSE).
