# Script Alignment TODO

## 1. Broker Evidence Bundle

- [ ] Expand `scripts/review.sh` to require the seven evidence reports:
  - `test_report.md`
  - `build_report.md`
  - `deployment_report.md`
  - `security_report.md`
  - `environment_report.md`
  - `availability_report.md`
  - `health_report.md`
- [ ] Remove approval-gate handling and stale approval comments from `scripts/review.sh`.
- [ ] Accept only `PASS`, `FAIL`, or `ERROR` as Broker outcomes.
- [ ] Require Broker `PASS` to include confidence >= `99.99`.
- [ ] Read and validate `metrics.confidence_percent` and `metrics.review_scores`.
- [ ] Verify `outcome`, `exit_code`, and aggregate confidence agree before promotion.
- [ ] Preserve the Broker JSON and review artifact for auditability.

## 2. Health Evidence

- [ ] Rename or add `health_report.md` generation in `scripts/post-deploy.sh`.
- [ ] Keep the current POC `results.md` until the health-report target migration is implemented.
- [ ] Update `.github/workflows/ci-cd.yml` to upload `health_report.md` or the current health evidence name consistently.

## 3. Missing Report Producers

- [ ] Add `scripts/security-report.sh` for application and network security evidence.
- [ ] Add `scripts/environment-report.sh` for runtime, platform, OS, containers, and infrastructure evidence.
- [ ] Add `scripts/availability-report.sh` for endpoint reachability, latency, error rate, and resilience evidence.
- [ ] Add CI stages for the security, environment, and availability report producers.
- [ ] Upload each report artifact from GitHub Actions.
- [ ] Merge all seven report artifacts into runner temporary storage before `scripts/review.sh`.

## 4. Report Contract

- [ ] Add common report fields to Test, Build, Deployment, Security, Environment, Availability, and Health reports:
  - `Commit`
  - `Stage`
  - `Generated at`
  - `Score: 0.00–100.00`
- [ ] Add report-specific findings and metrics required by the Broker templates.
- [ ] Keep report `Status` out of the evidence contract; Broker outcome remains PASS, FAIL, or ERROR.

## 5. Report Scores

- [ ] Implement the Test report score:
  - `(Passed / Total) x 100`
  - Exclude skipped tests from the passing percentage unless policy changes
- [ ] Implement the Build report score:
  - `100.00` when every required image builds and every digest exists
  - `0.00` on build failure or missing digest
- [ ] Implement the Deployment report score:
  - `100.00` when deployment succeeds and every digest matches
  - `0.00` on deployment failure or digest mismatch
- [ ] Implement the Security report score:
  - CRITICAL, HIGH, or MEDIUM sets score to `0.00`
  - WARNING deducts `2.00` per finding
  - INFO deducts `1.00` per finding
- [ ] Implement the Environment report score:
  - `(Passed required checks / Total required checks) x 100`
- [ ] Implement the Availability report score:
  - `(Successful required probes / Total required probes) x 100`
- [ ] Implement the Health report score:
  - `(Healthy required components / Total required components) x 100`
- [ ] Return `0.00` and ERROR for missing or invalid evidence.

## 6. Confidence and Promotion Policy

- [ ] Implement Broker confidence:
  - `(Test + Build + Deployment + Security + Environment + Availability + Health) / 7`
  - Round to two decimal places
- [ ] Block promotion at confidence below `99.99`.
- [ ] Enforce blocking CRITICAL, HIGH, or MEDIUM findings independently of confidence.

## 7. Immutable Promotion

- [ ] Preserve immutable promotion validation in `scripts/deploy.sh`.
- [ ] Verify build manifest commit matches `GITHUB_SHA`.
- [ ] Verify all three image digests match the reviewed dev deployment.
- [ ] Reuse the existing reviewed digests for prod; do not rebuild.

## 8. CI Promotion Gate

- [ ] Update CI promotion gating:
  - Block every non-PASS outcome
  - Allow the promotion job only for PASS with confidence >= `99.99`
  - Leave production unchanged for FAIL or ERROR
