#!/usr/bin/env bash
# Deploys k8s/ to $NAMESPACE with image $IMAGE (ECR repo:commit-SHA) and waits for the rollout.
set -euo pipefail
: "${NAMESPACE:?}" "${IMAGE:?}"
kubectl -n "$NAMESPACE" apply -f k8s/configmap.yaml -f k8s/service.yaml
kubectl -n "$NAMESPACE" patch configmap kyc-config --type merge -p "{\"data\":{\"APP_ENV\":\"$NAMESPACE\"}}"
sed "s#IMAGE_URI#${IMAGE}#" k8s/deployment.yaml | kubectl -n "$NAMESPACE" apply -f -
kubectl -n "$NAMESPACE" annotate deployment/kyc-verification kubernetes.io/change-cause="image ${IMAGE##*:}" --overwrite
kubectl -n "$NAMESPACE" rollout status deployment/kyc-verification --timeout=180s
kubectl -n "$NAMESPACE" get pods -l app=kyc-verification -o wide
