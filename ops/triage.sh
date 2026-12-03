#!/usr/bin/env bash
# Incident triage from the terminal: runs CloudWatch Logs Insights queries on the Container
# Insights application log group and prints (1) /verify requests, errors and p95 latency per
# version and (2) the latest errors with their correlation IDs.
# Usage: CLUSTER=ask-private-eks-kyc NAMESPACE=staging MINUTES=30 ./ops/triage.sh
set -euo pipefail
: "${CLUSTER:?}" "${NAMESPACE:=staging}" "${MINUTES:=30}"
LG="/aws/containerinsights/${CLUSTER}/application"

run() {  # $1 = query string; prints the result as a table
  local id
  id=$(aws logs start-query --log-group-name "$LG" --start-time $(( $(date +%s) - MINUTES * 60 )) \
        --end-time "$(date +%s)" --query-string "$1" --query queryId --output text)
  for _ in $(seq 1 30); do
    sleep 2
    [ "$(aws logs get-query-results --query-id "$id" --query status --output text)" = "Complete" ] && break
  done
  aws logs get-query-results --query-id "$id" --output json |
    jq -r '.results | if length == 0 then "(no rows)" else
             ((.[0] | map(.field)), (.[] | map(.value | tostring | .[0:26]))) | @tsv end' |
    column -t -s $'\t'
}

echo "== /verify by version (last ${MINUTES} min, namespace ${NAMESPACE})"
run "filter log_processed.service = 'kyc-verification' and log_processed.event = 'request'
  and log_processed.path = '/verify' and kubernetes.namespace_name = '${NAMESPACE}'
| stats count(*) as requests, sum(log_processed.status >= 500) as errors,
  round(100 * sum(log_processed.status >= 500) / count(*), 1) as error_pct,
  pct(log_processed.latency_ms, 95) as p95_ms by log_processed.version as version"

echo
echo "== latest errors with correlation ID"
run "filter log_processed.service = 'kyc-verification' and log_processed.level = 'ERROR'
  and kubernetes.namespace_name = '${NAMESPACE}'
  and log_processed.message = 'unhandled_error'
| fields @timestamp, log_processed.correlation_id as correlation_id, log_processed.version as version,
  log_processed.path as path, log_processed.error as error
| sort @timestamp desc | limit 6
| display @timestamp, correlation_id, version, path, error"
