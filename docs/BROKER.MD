# AI-Broker Reference

## Overview

**AI-Broker** is the external, independently maintained governance engine that reviews release evidence and controls production promotion.

It analyzes evidence using Gemini or Groq, applies organization policy and applicable controls, and returns PASS, FAIL, or ERROR. It does not deploy, roll back, or modify the application. Findings are model-generated recommendations, not verified vulnerabilities.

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

- `policies/` — Organization release policy and decision rules
- `controls/` — Requirements used to evaluate evidence
  - `standards/` — Compliance frameworks and control mappings
  - `security/` — Application and network security requirements
  - `availability/` — Endpoint, resilience, and uptime requirements
  - `environment/` — Runtime, platform, and infrastructure requirements
- `evidence/` — CI/CD test, build, deployment, and runtime evidence supplied for a release

Evaluation follows this order:

```text
Evidence -> Applicable controls -> Organization policy -> Broker outcome
```

Standards define applicable controls. Controls set the requirements against which evidence is evaluated. Organization policy determines how control findings affect the final PASS, FAIL, or ERROR outcome.

## Review Mode

This pipeline uses `pre_deploy` only. Review occurs after the dev-stage deployment and health check, before the production promotion decision.

The Broker evaluates these evidence reports:

| Report | Evidence |
|--------|----------|
| `test_report.md` | Unit, integration, and functional test results |
| `build_report.md` | Build status and immutable image digests |
| `deployment_report.md` | Deployment configuration and revision status |
| `security_report.md` | Application and network security findings |
| `environment_report.md` | Runtime, platform, and infrastructure validation |
| `availability_report.md` | Endpoint reachability, latency, and resilience checks |
| `health_report.md` | Service health and dependency status |

GitHub Actions creates the reports in temporary runner storage, and `scripts/review.sh` supplies the bundle to the read-only Broker container. The reports are not permanent source files.

The POC currently generates `test_report.md`, `build_report.md`, `deployment_report.md`, and `results.md` (the source for health evidence); the other three reports are required future evidence additions. The final report names should be normalized to the seven-name bundle above. The Broker must return ERROR unless all required reports for the selected policy are present and valid.

Developer-triggered pre-commit lint, secret, and dependency checks are not Broker evidence. They are the first local security gate and prevent a failed commit from entering CI. CI must independently repeat security validation for evidence review.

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

**Confidence threshold:** PASS requires at least 99.99% confidence that no CRITICAL, HIGH, or MEDIUM finding exists. FAIL is returned at lower confidence or for a CRITICAL, HIGH, or MEDIUM finding. ERROR is returned when evidence validation or analysis cannot complete.

The Broker must include the confidence value in `metrics.confidence_percent` and must not return PASS unless it is greater than or equal to 99.99.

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

Invoked by: **ci-cd.yml** workflow  
Script: **scripts/review.sh**  
Triggered: After the dev-stage deploy and health check complete  
Mode: Always `pre_deploy` (see [Review Modes](#review-modes))  
On PASS: `scripts/deploy.sh STAGE=prod` promotes the same digest

### Configuration

- Broker image pinned to approved GHCR digest
- Provider keys (Gemini, Groq) in protected CI secrets
- Evidence reports pre-filtered before submission (plain Markdown, no secrets by construction)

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
