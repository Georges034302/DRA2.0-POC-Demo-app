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

Each domain produces a score from `0.00` to `100.00`. Promotion confidence is the arithmetic mean of all seven scores:

```text
Promotion confidence =
(Tests + Build + Deployment + Security
+ Environment + Availability + Health) / 7
```

## Exit Codes & Outcomes

AI-Broker returns exit codes that represent policy decisions:

| Code | Outcome | Meaning | Action |
|------|---------|---------|--------|
| `0` | `PASS` | Findings comply with policy | Proceed to next stage |
| `10` | `FAIL` | Findings violate policy | Block release / Fail verification |
| `30` | `ERROR` | Scan incomplete or invalid | Block release / Fail verification |

Only PASS can authorize promotion. FAIL and ERROR both leave production unchanged.

## Policy Evaluation

### Pre-Deployment Policy (Default)

```
Finding Severity  →  Decision
─────────────────────────────
CRITICAL          →  FAIL (exit 10)
HIGH              →  FAIL (exit 10)
MEDIUM            →  FAIL (exit 10)
LOW               →  PASS (exit 0)
INFO              →  PASS (exit 0)
```

**Confidence threshold:** PASS requires the combined promotion confidence to be greater than or equal to `99.99%`, with no CRITICAL, HIGH, or MEDIUM finding blocking the release.

FAIL is returned below `99.99%` or when a blocking finding exists. ERROR is returned when evidence validation or analysis cannot complete.

The Broker must include each review score in `metrics.review_scores` and the combined value in `metrics.confidence_percent`. It must not return PASS unless `confidence_percent >= 99.99`.

## Input Validation

Broker validates the JSON request, relative evidence paths, UTF-8 encoding, and evidence size before analysis. Invalid input returns ERROR (exit 30) without analysis.

## Analysis Process

```
1. Input Validation
   └─ Check JSON, paths, encoding, sizes
   └─ If invalid → return ERROR (exit 30)

2. Redaction (Best-Effort)
   └─ Scan for and mask: API keys, tokens, passwords, PII

3. Model Analysis
   └─ Send redacted evidence to Gemini or Groq
   └─ Generate findings and recommendations

4. Policy Mapping
   └─ Evaluate findings against policy
   └─ Determine exit code

5. Return Result
   └─ JSON: outcome, summary, findings, policy version, metrics
```

Pre-filter credentials and personal or proprietary data before submission. Automatic redaction is best-effort and must not be relied upon.

## Result Format

Broker returns JSON with complete analysis:

```json
{
  "outcome": "PASS|FAIL|ERROR",
  "exit_code": 0,
  "summary": "Human-readable summary of key findings",
  "findings": [
    {
      "severity": "CRITICAL|HIGH|MEDIUM|LOW|INFO",
      "category": "Security|Compliance|Performance|Quality",
      "title": "Finding title",
      "description": "Detailed explanation",
      "recommendation": "How to address this finding"
    }
  ],
  "policy_version": "1.0.0",
  "metrics": {
    "evidence_items_analyzed": 5,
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

API keys, passwords, database credentials, private keys, personal data, proprietary algorithms, and customer data must be removed before Broker invocation. Automatic masking, including secret and API-key patterns, is only a secondary safeguard.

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

## Limitations

**What Broker Does NOT Do:**
- Build, compile, or execute code
- Deploy or modify the running application
- Roll back deployments
- Provide continuous monitoring
- Replace security audits or penetration testing
- Guarantee finding accuracy

**What Findings Are:** Model-generated, evidence-based recommendations. They are not verified vulnerabilities and do not trigger human approval in this pipeline.

---

**See Also:** [Architecture](ARCHITECTURE.MD) | [Operations](OPERATIONS.MD) | [Getting Started](USAGE.MD)

[Documentation Index](INDEX.MD)
