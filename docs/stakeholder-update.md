# KYC Verification Service: release status update

**To:** Head of Digital Onboarding, Risk & Compliance lead, Platform team
**From:** Service owner, KYC Verification
**Date:** 2026-12-02

## Bottom line

**Recommendation: HOLD the v2 production release.** v1 (image `d1d0aa8`) is running in staging and passes every check. v2 failed in staging: about 40% of `/verify` calls returned errors, and latency rose from ~1 ms to over 1 s. We rolled it back in staging within minutes, and no customer or production traffic was affected. v2 can go ahead once the sanctions-screening timeout is fixed and it passes the staging smoke test and a 15-minute soak with the alarm green.

## What happened (plain language)

- v2 added a new sanctions-screening step. In staging, that step timed out on about 4 in 10 requests.
- The health checks still passed, so Kubernetes saw nothing wrong. Our own checks caught it:
  - the post-deploy smoke test failed (6 of 20 calls);
  - the error-rate alarm went to ALARM.
- We rolled back with one command (`kubectl rollout undo`). Staging was healthy again in under 2 minutes.
- The production approval gate in the pipeline was never approved, so v2 never reached production.

## Production readiness checklist

| Item | Status |
|---|---|
| Pipeline: lint, unit tests and image build on every commit; image tagged with the commit SHA | Done |
| Manual approval gate before production (GitHub environment `production`) | Done |
| Pipeline authenticates to AWS with OIDC and has no stored keys | Designed (`ops/github-oidc-role.sh`). **Blocked:** the lab account cannot create the OIDC provider, so deploys run from CloudShell with the same scripts |
| Slim, non-root image pinned by digest (1.14 GB → 140 MB) | Done |
| Readiness/liveness probes, resource limits, ConfigMap + Secret, read-only filesystem | Done |
| JSON logs with correlation ID; Logs Insights triage query | Done |
| SLI/SLO defined; error-rate alarm | Done. The alarm has no SNS notification because the lab account denies SNS |
| Post-deploy smoke test that fails the release | Done (it caught v2) |
| Rollback tested | Done (`kubectl rollout undo`, under 2 min) |
| v2 sanctions-screening fix | **Open** |

## Risks and asks

1. **The sanctions-screening dependency has no timeout budget or fallback.** Ask: the engineering lead adds a 300 ms timeout and routes timeouts to `needs_human_review` (never auto-reject).
2. **No paging.** The alarm is visible in CloudWatch but has no SNS topic. Ask: the platform team creates an SNS topic or on-call integration in the production account.
3. **Keyless CI/CD is blocked by lab permissions.** Ask: an admin runs `ops/github-oidc-role.sh` once in the production account.
4. **Health checks did not catch the problem.** The smoke test and alarm stay mandatory gates for every release.

## Next update

After the v2 fix passes staging: smoke test 20/20 and 15 minutes with the alarm OK.
