#!/usr/bin/env bash
# Sends N /verify requests (default 300) through the ClusterIP Service, from inside a running
# app pod (the private worker nodes cannot pull public images, so no extra curl pod is used).
# Each request has its own correlation ID (traffic-<n>), so any failure can be found in the logs.
# Usage: NAMESPACE=staging N=300 ./ops/traffic.sh
set -euo pipefail
: "${NAMESPACE:=staging}" "${N:=300}"
kubectl -n "$NAMESPACE" exec deploy/kyc-verification -c api -- python -I -u -c "
import json, os, time, urllib.request
doc = {'document_type': 'passport', 'document_text': 'Name: Test User\nDate of birth: 1990-01-01\nPassport number: K1234567\nExpiry: 2031-01-01'}
ok = err = 0
for i in range(1, $N + 1):
    req = urllib.request.Request('http://kyc-verification/verify', data=json.dumps(doc).encode(), method='POST',
        headers={'content-type': 'application/json', 'x-api-key': os.environ['API_KEY'], 'x-correlation-id': f'traffic-{i}'})
    try:
        urllib.request.urlopen(req, timeout=10).read(); ok += 1
    except Exception:
        err += 1
    if i % 50 == 0:
        print(time.strftime('%H:%M:%S'), 'sent', i, 'ok', ok, 'errors', err)
    time.sleep(0.5)
print('DONE ok', ok, 'errors', err)
"
