# Postmortem: v2 release caused /verify errors and slow responses in staging

**Status:** Resolved (rolled back) · **Severity:** SEV-3 (staging only, synthetic data, no customer impact) · **Date:** 2026-12-03
**Format:** blameless. We look at the system and the process, not at people.

## Summary

Release v2 of the KYC Verification Service replaced the local watchlist check with a call to a remote
sanctions-screening API. In staging that call was slow (0.8–2.5 s) and timed out on about 4 in 10 requests.
The timeout was not handled, so `/verify` returned HTTP 500.

- Kubernetes probes check only `/health`, so the rollout reported success.
- The post-deploy smoke test failed (7 of 20 calls) and the error-rate alarm went to ALARM 4 minutes after the rollout.
- The alarm has no notification target (the lab account cannot create SNS topics), so **nobody was paged** and v2
  stayed in staging for about an hour until the alarm was checked by hand.
- We rolled back with `kubectl rollout undo` in 68 seconds. Production was never touched: its approval gate was never given.

## Impact

| | |
|---|---|
| Environment | staging only |
| Duration | 18:06 (v2 live) to 19:10 (rollback complete), about 64 minutes |
| Requests affected | 582 of 1,464 `/verify` calls on v2 returned HTTP 500 (39.8%) |
| Latency | v2 p95 2,395 ms vs v1 p95 3.3 ms |
| Customer / data impact | none: synthetic data, staging. Failed calls returned 500; no wrong verification decision was returned |

## Timeline (UTC, 2026-12-03)

| Time | Event |
|---|---|
| 18:02 | v1 (image `cb6169e`) live in staging; smoke test 20/20; synthetic traffic started |
| 18:03:07 | Alarm `kyc-staging-verify-error-rate`: INSUFFICIENT_DATA → OK |
| 18:05:25 | v2 (image tag `v2`) deployed to staging with `ops/deploy.sh` |
| 18:06:31 | Rollout reported "successfully rolled out" (probes on `/health` pass) |
| 18:07:07 | Smoke test: 7 of 20 `/verify` calls HTTP 500, exit code 1 (release gate fails) |
| 18:10:07 | Alarm OK → ALARM (error rate about 35–55% per minute) |
| 18:10–19:01 | **No response:** the alarm has no SNS/pager target. Synthetic traffic stopped at about 18:48 when the CloudShell session timed out, so the alarm went back to OK at 18:53 although v2 was still live |
| 19:01:53 | Traffic resumed; v2 still serving |
| 19:05:07 | Alarm OK → ALARM again; incident picked up |
| 19:08:30 | Triage with `ops/triage.sh` (Logs Insights): errors only on version v2, `unhandled_error` / `TimeoutError`, 37% error rate |
| 19:09:03 | `kubectl rollout undo` started |
| 19:10:11 | Rollback complete: image `cb6169e`; smoke test 20/20 |
| 19:10–19:13 | 250 follow-up requests, 0 errors |
| 19:14 | Alarm ALARM → OK (incident closed) |

## Detection

- **Smoke test** (`ops/smoke-test.sh`, 20 `/verify` calls through the Service) failed 3 minutes after the deploy.
  In the pipeline this fails `deploy-staging`, so `deploy-production` can never start.
- **Alarm** (5xx/requests > 1% in 3 of 5 one-minute periods, at least 20 requests a minute) fired 4 minutes after the rollout.
- **Probes did not detect it:** `/health` does not call the dependency.
- **Gap:** the alarm was visible only in the console. A quiet "OK" at 18:53 was caused by missing traffic, not by recovery.

## Triage evidence

```
version  requests  errors  error_pct  p95_ms
cb6169e  776       0       0          3.3
v2       1464      582     39.8       2394.9
```

Every failing request has a correlation ID (for example `traffic-235`) that leads to its `unhandled_error`
log line with `error = TimeoutError`, `version = v2`. `kubectl rollout history` showed revision 2 = `image v2`.

## Resolution

```bash
kubectl -n staging rollout undo deploy/kyc-verification
kubectl -n staging rollout status deploy/kyc-verification
NAMESPACE=staging ./ops/smoke-test.sh      # 20/20 OK
```

**Why rollback, not roll forward:** v1 was known-good minutes earlier and the undo takes about a minute with no build.
A fix needs code, review, build and a new soak while requests keep failing. v2 changed no data or schema, so going back
has no side effects.

## Root cause hypothesis

`screen_watchlist()` in v2 calls a remote dependency with no timeout budget and no fallback. A timeout raises an unhandled
exception, which the service turns into HTTP 500.

**Contributing factors**

- Unit tests replace `screen_watchlist()` with a stub, so CI never exercised the new dependency.
- Probes check only `/health`.
- The alarm has no notification, and missing traffic is treated as "not breaching", which hid the problem when traffic stopped.

## What went well

- SHA-tagged, immutable images and `revisionHistoryLimit` made rollback one command.
- JSON logs with correlation IDs turned triage into one query.
- The production approval gate kept v2 out of production.

## Action items

| # | Action | Type | Owner | Due |
|---|---|---|---|---|
| 1 | Add a 300 ms timeout to sanctions screening; on timeout return `needs_human_review` (never 500, never auto-reject) | Corrective | Engineering lead | before the v2 retry |
| 2 | Add a unit test that injects a dependency timeout and expects 200 + `needs_human_review` | Corrective | Engineering lead | before the v2 retry |
| 3 | Make the smoke test a required pipeline gate and add a canary step (1 pod, 10 minutes, alarm green) before full rollout | Preventive | Platform team | 1 week |
| 4 | Connect the alarm to SNS/on-call and add a p95 latency alarm (> 500 ms) | Preventive | Platform team | production account setup |
| 5 | Add a "no traffic" alarm on `VerifyRequests` so silence is not mistaken for health | Preventive | Service owner | 1 week |
