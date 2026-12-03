# Production Readiness Checklist - KYC Verification Service

Mark each item **Ready**, **At risk**, or **Not ready**, and give the evidence. An honest "Not ready" is better than an unproven "Ready".

| Area | Item | Status | Evidence / note |
|---|---|---|---|
| Security | No secrets or long-lived AWS keys in the repo or GitHub (OIDC only) | | |
| Security | Containers run as non-root, image pinned and scanned | | |
| Security | Sensitive config held in a Kubernetes Secret, not in the image | | |
| Security | Least-privilege IAM for the pipeline | | |
| Operations | At least 2 replicas, requests/limits, liveness and readiness probes | | |
| Operations | Structured logs with correlation ID, searchable in CloudWatch | | |
| Operations | SLI/SLO defined and an actionable alarm in place | | |
| Operations | Runbook exists and was used by someone who did not build the service | | |
| Release | CI: lint, test, build; image tagged with commit SHA | | |
| Release | Production needs manual approval | | |
| Release | Smoke test / canary gate before promotion | | |
| AI / model | Confidence threshold set; low confidence goes to human review | | |
| AI / model | Accuracy measured on a labelled (synthetic) test set | | |
| AI / model | No real customer data used in testing | | |
| Cost | Right-sized requests/limits; staging can scale down out of hours | | |
| Rollback | Rollback tested (`kubectl rollout undo`) and time to recover known | | |
