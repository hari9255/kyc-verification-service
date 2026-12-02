#!/usr/bin/env bash
# Metric filters on the Container Insights application log group + one actionable alarm:
#   /verify 5xx error rate > 1% in 3 of 5 one-minute periods (at least 20 requests).
# Usage: CLUSTER=ask-private-eks-v3 NAMESPACE=staging [SNS_TOPIC_ARN=arn:...] ./ops/setup-alarm.sh
set -euo pipefail
: "${CLUSTER:?}" "${NAMESPACE:=staging}"
LG="/aws/containerinsights/${CLUSTER}/application"
NS_METRICS="KYC/Verification"

aws logs put-metric-filter --log-group-name "$LG" --filter-name "kyc-${NAMESPACE}-verify-requests" \
  --filter-pattern "{ \$.service = \"kyc-verification\" && \$.event = \"request\" && \$.path = \"/verify\" && \$.kubernetes.namespace_name = \"${NAMESPACE}\" }" \
  --metric-transformations metricName=VerifyRequests,metricNamespace=$NS_METRICS,metricValue=1,defaultValue=0,dimensions="{Env=\$.env}"

aws logs put-metric-filter --log-group-name "$LG" --filter-name "kyc-${NAMESPACE}-verify-5xx" \
  --filter-pattern "{ \$.service = \"kyc-verification\" && \$.event = \"request\" && \$.path = \"/verify\" && \$.status >= 500 && \$.kubernetes.namespace_name = \"${NAMESPACE}\" }" \
  --metric-transformations metricName=Verify5xx,metricNamespace=$NS_METRICS,metricValue=1,defaultValue=0,dimensions="{Env=\$.env}"

aws logs put-metric-filter --log-group-name "$LG" --filter-name "kyc-${NAMESPACE}-verify-latency" \
  --filter-pattern "{ \$.service = \"kyc-verification\" && \$.event = \"request\" && \$.path = \"/verify\" && \$.kubernetes.namespace_name = \"${NAMESPACE}\" }" \
  --metric-transformations metricName=VerifyLatencyMs,metricNamespace=$NS_METRICS,metricValue='$.latency_ms',unit=Milliseconds,dimensions="{Env=\$.env}"

ACTIONS=()
[ -n "${SNS_TOPIC_ARN:-}" ] && ACTIONS=(--alarm-actions "$SNS_TOPIC_ARN" --ok-actions "$SNS_TOPIC_ARN")

cat > /tmp/kyc-alarm-metrics.json <<EOF
[
  {"Id": "errors",   "MetricStat": {"Metric": {"Namespace": "$NS_METRICS", "MetricName": "Verify5xx",      "Dimensions": [{"Name": "Env", "Value": "$NAMESPACE"}]}, "Period": 60, "Stat": "Sum"}, "ReturnData": false},
  {"Id": "requests", "MetricStat": {"Metric": {"Namespace": "$NS_METRICS", "MetricName": "VerifyRequests", "Dimensions": [{"Name": "Env", "Value": "$NAMESPACE"}]}, "Period": 60, "Stat": "Sum"}, "ReturnData": false},
  {"Id": "error_rate", "Expression": "IF(requests >= 20, 100 * errors / requests, 0)", "Label": "/verify 5xx error rate (%)", "ReturnData": true}
]
EOF

aws cloudwatch put-metric-alarm --alarm-name "kyc-${NAMESPACE}-verify-error-rate" \
  --alarm-description "SLO guard: /verify 5xx rate > 1% (3 of 5 min). Runbook: check Logs Insights by correlation_id; if a new release, kubectl rollout undo." \
  --metrics file:///tmp/kyc-alarm-metrics.json --comparison-operator GreaterThanThreshold --threshold 1 \
  --evaluation-periods 5 --datapoints-to-alarm 3 --treat-missing-data notBreaching "${ACTIONS[@]}"

aws cloudwatch describe-alarms --alarm-names "kyc-${NAMESPACE}-verify-error-rate" \
  --query 'MetricAlarms[0].[AlarmName,StateValue,Threshold,EvaluationPeriods,DatapointsToAlarm]' --output table
