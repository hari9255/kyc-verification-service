# Incident Runbook - KYC Verification Service

Fill this in during the incident. Times in UTC. Keep it blameless: describe systems and decisions, not people.

## 1. Summary

| Field | Value |
|---|---|
| Incident ID | INC-____ |
| Service / environment | kyc-verification / staging |
| Severity (SEV1-SEV4) | |
| Status | Investigating / Mitigated / Resolved |
| Incident commander | |
| Detected by | Alarm / user report / pipeline |

## 2. Symptom and business impact

- What users see:
- Which requests are affected (endpoint, % of calls):
- Business impact (customers who cannot finish onboarding, SLA risk):

## 3. Evidence

| Signal | Where to look | What you saw |
|---|---|---|
| Alarm state | CloudWatch > Alarms | |
| Error rate / latency | CloudWatch metrics | |
| Error logs by correlation ID | CloudWatch Logs Insights | |
| Pod health | `kubectl get pods`, `kubectl describe pod` | |
| What changed | `kubectl rollout history`, pipeline runs | |

## 4. Decision

- Option chosen: Roll back / Roll forward / Other
- Why:

## 5. Mitigation steps (commands run)

```
```

## 6. Recovery verification

- Health checks:
- Error rate back to baseline at (time):
- Alarm back to OK at (time):

## 7. Timeline

| Time (UTC) | Event |
|---|---|
| | |

## 8. Follow-up actions

| Action | Type (corrective / preventive) | Owner | Due |
|---|---|---|---|
| | | | |
