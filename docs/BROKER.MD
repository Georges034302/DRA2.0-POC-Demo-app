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

This pipeline uses `pre_deploy` review only. Review occurs after the dev-stage deployment and health check, before the production promotion decision.

The Broker performs seven independent review modes, one for each evidence report:

| Review mode | Evidence domain |
|-------------|-----------------|
| Tests | Functional and post-commit test results |
| Build | Build status and immutable image digests |
| Deployment | Deployment configuration and revision status |
| Security | Application and network security findings |
| Environment | Runtime, platform, and infrastructure validation |
| Availability | Endpoint reachability, latency, and resilience |
| Health | Service health and dependency status |

Each review mode produces a confidence score from `0.00` to `100.00`. The seven report scores are combined into one promotion confidence:

```text
Promotion confidence =
(Test score + Build score + Deployment score + Security score
+ Environment score + Availability score + Health score) / 7
```

GitHub Actions creates the reports in temporary runner storage, and `scripts/review.sh` supplies the bundle to the read-only Broker container. The reports are not permanent source files.

The POC currently provides test, build, deployment, and health evidence. Security, environment, and availability reporting are future additions. The Broker returns ERROR until every report required by the active policy is present and valid.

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

Invoked by: **ci-cd.yml** workflow  
Script: **scripts/review.sh**  
Triggered: After the dev-stage deploy and health check complete  
Mode: Always `pre_deploy` (see [Review Method](#review-method))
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
