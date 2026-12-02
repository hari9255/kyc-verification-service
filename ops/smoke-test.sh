#!/usr/bin/env bash
# Calls /health and /verify 20 times through the ClusterIP Service from inside a running pod.
# python -I ignores PYTHONPATH, so the OpenTelemetry auto-instrumentation that the
# CloudWatch add-on injects does not add log noise to this check.
# Fails the pipeline on any non-200 answer (the gate that would have stopped the v2 release).
set -euo pipefail
: "${NAMESPACE:?}"
kubectl -n "$NAMESPACE" exec deploy/kyc-verification -c api -- python -I -c '
import json, os, urllib.request
base = "http://kyc-verification"
doc = {"document_type": "passport", "document_text": "Name: Test User\nDate of birth: 1990-01-01\nPassport number: K1234567\nExpiry: 2031-01-01"}
print("GET /health ->", urllib.request.urlopen(base + "/health", timeout=5).status)
fails = 0
for i in range(20):
    req = urllib.request.Request(base + "/verify", data=json.dumps(doc).encode(), method="POST",
        headers={"content-type": "application/json", "x-api-key": os.environ["API_KEY"], "x-correlation-id": f"smoke-{i}"})
    try:
        r = urllib.request.urlopen(req, timeout=5)
        print("POST /verify", i, "->", r.status, json.loads(r.read())["decision"])
    except Exception as e:
        fails += 1
        print("POST /verify", i, "-> FAILED", e)
print("failures:", fails)
raise SystemExit(1 if fails else 0)
'
