# Postmortem: v2 release raised /verify errors and latency in staging

**Status:** Resolved (rolled back) · **Severity:** SEV-3 (staging only, no customer impact) · **Date:** 2026-12-02
**Format:** blameless. We look at the system and the process, not the people.

## Summary

v2 of the KYC Verification Service added a sanctions-screening call before each verification. In staging this call timed out on about 40% of requests:

- `/verify` returned HTTP 500 on those requests;
- p50 latency rose from about 1 ms to over 1 s.

Readiness and liveness probes only check `/health`, so Kubernetes marked the pods healthy and finished the rollout. Two other checks caught it:

- the post-deploy smoke test failed (6 of 20 calls);
- the `/verify` error-rate alarm went to ALARM.

We rolled back to the previous revision with `kubectl rollout undo`. Production was never touched, because the pipeline's production approval was never given.

## Impact

| | |
|---|---|
| Environment | staging only |
| Duration | about 11 minutes from v2 rollout (19:36) to recovery (19:47); the alarm cleared at 19:50 |
| Requests affected | 79 of 188 `/verify` calls on v2 (42%) returned 500; p95 latency 1745 ms (v1: 0 errors, p50 1.4 ms) |
| Customer impact | none (synthetic data, staging) |
| Data impact | none. Failed requests returned 500; no wrong verification decision was returned |

## Timeline (UTC)

| UTC (2026-12-02) | Event |
|---|---|
| 19:35 | Metric filters and the error-rate alarm created for staging (alarm OK) |
| 19:35:32 | v2 (image tag v2) deployed to staging with ops/deploy.sh |
| 19:36:30 | Rollout reported successful: readiness/liveness probes on /health pass |
| 19:36:53 | Post-deploy smoke test: 6 of 20 /verify calls return HTTP 500, exit code 1 (release gate fails) |
| 19:40:46 | Synthetic traffic starts (ops/traffic.sh, ~34 requests/min) |
| 19:41 | First minute with /verify 5xx rate above 1% (about 40%) |
| 19:44:04 | Alarm kyc-staging-verify-error-rate: OK -> ALARM |
| 19:44-19:45 | Triage in Logs Insights: unhandled TimeoutError only on version v2; v2 p95 1745 ms vs v1 p50 1.4 ms |
| 19:46:05 | kubectl rollout undo started |
| 19:47:03 | Rollback complete: revision 3 = image d1d0aa8 |
| 19:47:30 | Smoke test 20/20 passed; 240 follow-up requests, 0 errors |
| 19:50:04 | Alarm: ALARM -> OK (incident closed) |

## Detection

- **Smoke test** (`ops/smoke-test.sh`): 20 `/verify` calls through the Service, run right after rollout. It exited 1 with 6 failures. In the pipeline this fails `deploy-staging`, so `deploy-production` can never start.
- **Alarm** `kyc-staging-verify-error-rate`: 5xx/requests > 1% in 3 of 5 one-minute periods, with at least 20 requests per minute. It went to ALARM.
- **Probes did not detect it:** `/health` does not call the dependency, so the rollout reported "successfully rolled out".

## Triage

1. Opened the alarm. The error rate jumped right after the deployment.
2. Logs Insights (`ops/logs-insights-errors.query`): the failures were `unhandled_error` with `error = TimeoutError`, only on pods running `version = v2`, on `path = /verify`. The correlation ID of any failing call led straight to its log lines.
3. Latency: `log_processed.latency_ms` went from about 1 ms (v1) to 600–1800 ms (v2).
4. `kubectl rollout history` showed revision 2 = `image v2`, which matched the start of the errors.

## Resolution

```bash
kubectl -n staging rollout undo deploy/kyc-verification
kubectl -n staging rollout status deploy/kyc-verification
NAMESPACE=staging ./ops/smoke-test.sh      # 20/20 OK
```

The alarm went back to OK after the next clean evaluation periods.

## Root cause

The new `_sanctions_screening()` step calls a slow dependency (simulated as 0.6–1.8 s with a 40% timeout):

- it has no timeout budget;
- it has no fallback;
- a timeout raises an unhandled exception, which becomes HTTP 500.

**Contributing factors:**

- The unit tests skip the dependency (it is only called outside `local`/`test`), so CI stayed green.
- The probes check only `/health`.

## What went well

- The SHA-tagged, immutable image and `revisionHistoryLimit` made rollback a single command.
- Correlation IDs plus JSON logs made triage take minutes.
- The production approval gate kept v2 out of production.

## Action items

| # | Action | Owner | Due |
|---|---|---|---|
| 1 | Add a 300 ms timeout to sanctions screening. On timeout return `needs_human_review` (never auto-reject, never 500) | Engineering lead | before the v2 retry |
| 2 | Add a unit test that injects a dependency timeout and checks the response is 200 + `needs_human_review` | Engineering lead | before the v2 retry |
| 3 | Add a p95 latency alarm (`VerifyLatencyMs` > 500 ms) next to the error-rate alarm | Service owner | 1 week |
| 4 | Connect the alarm to SNS / on-call (denied in the lab account) | Platform team | production account setup |
| 5 | Use the GitHub OIDC role (`ops/github-oidc-role.sh`) so the pipeline deploys and runs the smoke test itself | Platform admin | production account setup |
| 6 | Require a 15-minute staging soak with the alarm OK before anyone approves the production gate | Release manager | now |
