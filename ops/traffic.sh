#!/usr/bin/env bash
# Sends N /verify requests (default 300, ~2 per second) through the Service from a temporary curl pod.
# Each request has its own correlation ID (traffic-<n>), so any failure can be found in the logs.
# Usage: NAMESPACE=staging N=300 ./ops/traffic.sh
set -euo pipefail
: "${NAMESPACE:=staging}" "${N:=300}"
KEY=$(kubectl -n "$NAMESPACE" get secret kyc-secrets -o jsonpath='{.data.API_KEY}' | base64 -d)
kubectl -n "$NAMESPACE" run traffic-$RANDOM --rm -i --restart=Never --quiet \
  --image=public.ecr.aws/curl/curl:latest --overrides='{"spec":{"securityContext":{"runAsNonRoot":true,"runAsUser":10001}}}' \
  --command -- sh -c "
ok=0; err=0
for i in \$(seq 1 $N); do
  code=\$(curl -s -o /dev/null -w '%{http_code}' -m 10 -X POST http://kyc-verification/verify \
    -H 'content-type: application/json' -H 'x-api-key: $KEY' -H \"x-correlation-id: traffic-\$i\" \
    -d '{\"document_type\":\"passport\",\"document_text\":\"Name: Test User\\nDate of birth: 1990-01-01\\nPassport number: K1234567\\nExpiry: 2031-01-01\"}')
  if [ \"\$code\" = 200 ]; then ok=\$((ok+1)); else err=\$((err+1)); fi
  [ \$((i % 50)) = 0 ] && echo \"sent \$i  ok=\$ok  errors=\$err\"
  sleep 0.5
done
echo \"DONE ok=\$ok errors=\$err\""
