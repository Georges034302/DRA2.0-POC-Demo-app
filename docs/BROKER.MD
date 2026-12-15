# AI-Broker Reference

## Overview

**AI-Broker** is an external, independently maintained governance engine that evaluates release evidence and authorizes production promotion.

The Broker analyzes evidence using an AI provider, applies organization policy and applicable controls, and returns PASS, FAIL, or ERROR. It may use providers such as Gemini or Groq but is not limited to them. CI/CD promotes the reviewed image from dev to prod only on PASS at confidence >= 99.99%; production remains unchanged otherwise.

## Broker Structure

The Broker separates governance rules from pipeline evidence:

```text
policies/
controls/
  standards/
  security/
  availability/
  environment/
evidence/
```

- `policies/` — Organization policy documents, release rules, confidence thresholds, and PASS/FAIL/ERROR mappings
- `controls/` — Requirements used to evaluate evidence
  - `standards/` — Compliance frameworks, control mappings, and applicable standard requirements
  - `security/` — Application security, network security, secret handling, and dependency requirements
  - `availability/` — Endpoint reachability, latency, resilience, and uptime requirements
  - `environment/` — Runtime configuration, platform, container, OS, and infrastructure requirements
- `evidence/` — CI/CD test, build, deployment, security, availability, environment, and health reports supplied for a release

Evaluation follows this order:

```text
Evidence -> Applicable controls -> Organization policy -> Broker outcome
```


## Review Method

The pipeline uses `pre_deploy` review after the dev-stage deployment and health check.

The Broker evaluates seven evidence domains:

| Domain | Runtime report |
|--------|----------------|
| Tests | `test_report.md` |
| Build | `build_report.md` |
| Deployment | `deployment_report.md` |
| Security | `security_report.md` |
| Environment | `environment_report.md` |
| Availability | `availability_report.md` |
| Health | `health_report.md` |

GitHub Actions creates these reports in temporary runner storage. `scripts/review.sh` supplies the bundle to the read-only Broker container.

## Broker Evidence Report Formats

All reports are UTF-8 Markdown and must use the following common fields:

```markdown
# <Domain> Report

- Commit:
- Stage: dev | prod
- Generated at:
- Score: 0.00–100.00
```

### Test Report

```markdown
# Test Report

- Commit:
- Stage:
- Generated at:
- Suites: DB | TASKS | SECURITY
- Total:
- Passed:
- Failed:
- Errors:
- Skipped:
- Score:
```

### Build Report

```markdown
# Build Report

- Commit:
- Stage:
- Generated at:
- Frontend digest:
- Backend digest:
- Database digest:
- Build failures:
- Score:
```

### Deployment Report

```markdown
# Deployment Report

- Commit:
- Stage:
- Generated at:
- Revision:
- Provisioning status:
- Frontend digest:
- Backend digest:
- Database digest:
- Deployment URL:
- Score:
```

### Security Report

```markdown
# Security Report

- Commit:
- Stage:
- Generated at:
- Critical findings:
- High findings:
- Medium findings:
- Warning findings:
- Informational findings:
- Score:
```

### Environment Report

```markdown
# Environment Report

- Commit:
- Stage:
- Generated at:
- Runtime:
- Platform:
- OS:
- Container status:
- Infrastructure checks:
- Score:
```

### Availability Report

```markdown
# Availability Report

- Commit:
- Stage:
- Generated at:
- Endpoint:
- Reachable:
- Latency:
- Error rate:
- Resilience checks:
- Score:
```

### Health Report

```markdown
# Health Report

- Commit:
- Stage:
- Generated at:
- Frontend:
- Backend:
- Database:
- Dependency status:
- Log checks:
- Score:
```

## Broker Score Calculation Matrix

Each report produces a score from `0.00` to `100.00`:

| Domain | Required evidence | Report score |
|--------|-------------------|--------------|
| Tests | Total, passed, failed, errors, skipped | `(Passed / Total) x 100`, excluding skipped tests; missing or invalid totals produce ERROR and `0.00` |
| Build | Required image digests and build failures | `100.00` when every required image builds; `0.00` on any build failure or missing digest |
| Deployment | Stage, revision, provisioning status, digests | `100.00` when deployment succeeds and every digest matches; `0.00` otherwise |
| Security | CRITICAL, HIGH, MEDIUM, WARNING, INFO findings | `100.00 - (2.00 x WARNING count) - (1.00 x INFO count)`; CRITICAL, HIGH, or MEDIUM sets score to `0.00` |
| Environment | Runtime, platform, OS, containers, infrastructure checks | `(Passed required checks / Total required checks) x 100`; missing or invalid evidence produces ERROR and `0.00` |
| Availability | Endpoint reachability, latency, error rate, resilience checks | `(Successful required probes / Total required probes) x 100`; missing or invalid evidence produces ERROR and `0.00` |
| Health | Frontend, backend, database, dependencies, log checks | `(Healthy required components / Total required components) x 100`; missing or invalid evidence produces ERROR and `0.00`. Only the frontend's `/health` endpoint is externally reachable and counted toward the score (total=1); backend and database use internal-only ingress and are reported as "Not directly probed," not scored. |

## Broker Confidence Formula

The final confidence is the arithmetic mean of the seven report scores, rounded to two decimal places:

```text
Confidence =
(Test score + Build score + Deployment score + Security score
+ Environment score + Availability score + Health score) / 7
```

## Broker Result Format

Broker returns JSON with complete analysis:

```json
{
  "outcome": "PASS|FAIL|ERROR",
  "exit_code": 0,
  "summary": "Human-readable summary of key findings",
  "findings": [
    {
      "severity": "CRITICAL|HIGH|MEDIUM|WARNING|INFO",
      "category": "Security|Compliance|Performance|Quality",
      "title": "Finding title",
      "description": "Detailed explanation",
      "recommendation": "How to address this finding"
    }
  ],
  "policy_version": "1.0.0",
  "metrics": {
    "evidence_items_analyzed": 7,
    "scan_duration_ms": 2345,
    "model_used": "gemini-2.0-flash|groq-large",
    "review_scores": {
      "tests": 100.00,
      "build": 100.00,
      "deployment": 100.00,
      "security": 100.00,
      "environment": 100.00,
      "availability": 100.00,
      "health": 99.93
    },
    "confidence_percent": 99.99
  }
}
```

## Sensitive Data Handling

Evidence must exclude credentials, tokens, private keys, PII, customer data, and proprietary information. Pre-filter reports before Broker invocation; detect-secrets checks and automatic masking are secondary controls.

## Error Handling

| Error | Cause | Recovery |
|-------|-------|----------|
| `Invalid JSON` | Malformed request | Check request structure in review script |
| `Path traversal` | Evidence path contains `../` or absolute path | Use relative paths only |
| `Encoding error` | Invalid UTF-8 in evidence | Ensure all text is valid UTF-8 |
| `Size limit exceeded` | Evidence item too large | Reduce size or pre-filter content |
| `Provider error` | Gemini/Groq API failure | Check API availability and quotas |
| `Unknown error` | Unexpected failure | Check broker container logs and image digest |

## Workflow Integration

```mermaid
flowchart LR
    A["CI/CD<br/>ci-cd.yml"] --> B["Dev Deploy<br/>Health Check"]
    B --> C["Broker Invocation<br/>scripts/review.sh"]
    C --> D["Seven Evidence Reviews"]
    D --> E{"Broker Review<br/>Confidence >= 99.99%"}
    E -->|"PASS"| F["Promote<br/>scripts/deploy.sh STAGE=prod"]
    E -->|"FAIL / ERROR"| G["Do Not Promote<br/>Production Unchanged"]

    style A fill:#4A90E2,stroke:#000,stroke-width:2px,color:#fff
    style B fill:#16A085,stroke:#000,stroke-width:2px,color:#fff
    style C fill:#9B59B6,stroke:#000,stroke-width:2px,color:#fff
    style D fill:#9B59B6,stroke:#000,stroke-width:2px,color:#fff
    style E fill:#34495E,stroke:#000,stroke-width:2px,color:#fff
    style F fill:#27AE60,stroke:#000,stroke-width:2px,color:#fff
    style G fill:#E74C3C,stroke:#000,stroke-width:2px,color:#fff
```

`scripts/review.sh` runs after the dev-stage deployment and health check. Broker review always uses `pre_deploy` mode.

**See Also:** [Architecture](ARCHITECTURE.MD) | [Operations](OPERATIONS.MD) | [Getting Started](USAGE.MD)

[Documentation Index](INDEX.MD)
