# Incident Runbook - KYC Verification Service (completed)

## 1. Summary

| Field | Value |
|---|---|
| Incident ID | INC-0001 |
| Service / environment | kyc-verification / staging (cluster ask-private-eks-kyc) |
| Severity | SEV-3 (staging, synthetic data). Would be SEV-1 in production: onboarding blocked |
| Status | Resolved |
| Incident commander | FDE on duty |
| Detected by | Post-deploy smoke test (18:07) and CloudWatch alarm (18:10) |

## 2. Symptom and business impact

- What users see: `/verify` returns HTTP 500 `{"error":"internal_error","correlation_id":...}` on about 40% of calls; the rest take 1–2.5 s.
- Affected: `POST /verify` only; `/health` is fine.
- Business impact if in production: about 4 in 10 customers could not finish KYC onboarding; the rest wait longer.

## 3. Evidence

| Signal | Where | What we saw |
|---|---|---|
| Alarm | `aws cloudwatch describe-alarm-history` | OK → ALARM at 18:10:07 and 19:05:07 |
| Error rate / latency | `ops/triage.sh` (Logs Insights) | v2: 582/1,464 errors (39.8%), p95 2,395 ms; v1: 0/776, p95 3.3 ms |
| Error logs by correlation ID | Logs Insights | `unhandled_error`, `TimeoutError`, version v2 (e.g. `traffic-235`) |
| Pod health | `kubectl get pods` | All pods Running/Ready (probes only check /health) |
| What changed | `kubectl rollout history` | revision 2 = `image v2` |

## 4. Decision

Roll back. v1 is known-good, rollback is one command with no build, and v2 changed no data or schema.

## 5. Mitigation steps

```bash
kubectl -n staging rollout undo deploy/kyc-verification
kubectl -n staging rollout status deploy/kyc-verification
kubectl -n staging get deploy kyc-verification -o jsonpath='{.spec.template.spec.containers[0].image}'
NAMESPACE=staging ./ops/smoke-test.sh
```

## 6. Recovery verification

- Image back to `kyc-verification-service:cb6169e9...` at 19:10:11; smoke test 20/20.
- 250 follow-up requests, 0 errors (19:10–19:13).
- Alarm ALARM → OK by 19:14.

## 7. Timeline

See `docs/postmortem.md`.

## 8. Follow-up actions

| Action | Type | Owner | Due |
|---|---|---|---|
| Timeout + human-review fallback for screening | Corrective | Engineering lead | before v2 retry |
| Smoke test as required gate + canary step | Preventive | Platform team | 1 week |
| SNS/on-call for the alarm; no-traffic alarm | Preventive | Platform team | production setup |
