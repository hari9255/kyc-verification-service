# KYC Verification Service (FDE capstone)

FastAPI service that reads a KYC document (synthetic text only), extracts fields and returns a
verification summary with a confidence score. Low-confidence results go to a human reviewer;
the service never rejects a customer by itself.

| Path | What it is |
|---|---|
| `app/main.py` | Service: `POST /verify`, `GET /health`, JSON logs with a correlation ID |
| `tests/` | Unit tests (pytest) |
| `Dockerfile.before` | Starter image: full base, root, copies everything |
| `Dockerfile`, `.dockerignore` | Production image: slim, multi-stage, non-root |
| `k8s/` | Deployment (2 replicas, probes, limits), Service, ConfigMap, Secret template |
| `.github/workflows/ci-cd.yml` | Lint, test, build, push to ECR (OIDC), deploy staging, approval, production |
| `ops/` | Deploy and smoke-test scripts, AWS setup, Logs Insights query, alarm |
| `docs/` | Postmortem and stakeholder update |

Run locally:

```bash
pip install -r requirements-dev.txt && pytest -q
uvicorn app.main:app --port 8000
curl -s localhost:8000/verify -H 'content-type: application/json' \
  -d '{"document_type":"passport","document_text":"Name: Asha Rao\nDate of birth: 1990-04-12\nPassport number: K1234567\nExpiry: 2031-08-30"}'
```
