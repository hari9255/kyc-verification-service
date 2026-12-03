# KYC Verification Assistant: release status update

**To:** Head of Operations, Meridian Bank · **Cc:** Risk & Compliance lead, Platform team
**From:** Forward Deployed Engineer, KYC Verification · **Date:** 2026-12-03

## Bottom line up front

**Recommendation: HOLD the production release.**
Version 1 is running safely in staging and passed every check. Version 2 failed in staging: about 4 in 10
verification requests returned errors and the rest were 1–2 seconds slower. We put staging back on version 1
in about a minute. No customer and no production system was affected. We will be ready to go to production with
version 1 once the three items marked **Not ready** below are closed (estimated one week).

## What was delivered

- The service now builds, tests and packages itself automatically every time code changes.
- It runs in our AWS staging environment on two copies, so one failure does not stop it.
- Every request can be traced end to end, and a dashboard alarm watches the error rate.
- Releases to production need a named person to approve them.
- Customers are never rejected automatically: any uncertain result goes to a human reviewer.

## What failed and how it was fixed

Version 2 added a new sanctions-screening step. The external screening check was slow and often did not answer,
and the service did not handle that. Our automatic checks caught it: the post-release test failed and the alarm
went red. Because the alarm does not yet notify anyone, the problem sat in staging for about an hour before it was
picked up. We then rolled back to version 1 in 68 seconds, confirmed that errors dropped to zero, and the alarm
returned to green.

## Production readiness checklist

| Area | Item | Status |
|---|---|---|
| Security | No passwords or AWS keys stored in the code or in GitHub; app key held in a Kubernetes Secret | Ready |
| Security | Container runs as a non-root user; slim, pinned image (1.14 GB → 140 MB); image scanning on push | Ready |
| Security | Pipeline signs in to AWS without stored keys (OIDC) | **Not ready**: blocked by lab account permissions; script ready for the admin |
| Operations | Two copies, health checks, resource limits | Ready |
| Operations | Searchable logs with a request ID; error query; SLO (99% of verifications succeed over 30 days) and alarm | Ready |
| Operations | Alarm notifies the on-call engineer | **Not ready**: no notification channel yet (this incident shows why it matters) |
| Operations | Runbook and rollback used successfully by someone who did not build the service | Ready |
| AI / model | Confidence threshold 0.85; low confidence and watchlist hits go to human review | Ready |
| AI / model | Accuracy measured on a labelled test set | **At risk**: only 4 synthetic samples so far |
| AI / model | No real customer data used | Ready |
| Cost | Small resource limits; 3 small nodes; staging can be scaled down out of hours | Ready |
| Rollback | One-command rollback, tested today (68 seconds) | Ready |
| Release | Post-release test blocks bad releases; production approval gate | Ready (canary step planned) |

## Top 3 risks and mitigations

| # | Risk | Mitigation | Owner |
|---|---|---|---|
| 1 | The screening provider is slow or down and blocks onboarding | Time limit plus "send to human review" fallback; latency alarm | Engineering lead |
| 2 | Alarms fire but nobody is told | Notification channel and on-call rota before go-live | Platform team |
| 3 | Releases still depend on a person running scripts | Admin creates the keyless pipeline role so the pipeline deploys by itself | Platform admin |

## Next steps

| Step | Owner | When |
|---|---|---|
| Fix the screening timeout and add a test for it | Engineering lead | this week |
| Set up alarm notifications and a "no traffic" alarm | Platform team | this week |
| Build a labelled test set of 200 synthetic documents and report accuracy | Data science lead | next week |
| Re-run staging for v2 with a 15-minute soak, then ask for production approval | FDE | after the fixes |
