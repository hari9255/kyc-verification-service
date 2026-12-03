#!/usr/bin/env bash
# Instructor pre-setup, after the cluster is ACTIVE: namespaces, ECR repository, Container Insights.
# Usage: bash instructor/01-setup-cluster-resources.sh
set -euo pipefail
CLUSTER=${CLUSTER:-ask-private-eks-kyc}; REGION=${REGION:-us-east-1}; REPO=${REPO:-kyc-verification-service}
aws eks update-kubeconfig --name "$CLUSTER" --region "$REGION"
kubectl create namespace staging --dry-run=client -o yaml | kubectl apply -f -
kubectl create namespace production --dry-run=client -o yaml | kubectl apply -f -
aws ecr describe-repositories --repository-names "$REPO" >/dev/null 2>&1 || \
  aws ecr create-repository --repository-name "$REPO" --image-scanning-configuration scanOnPush=true \
    --image-tag-mutability IMMUTABLE --query repository.repositoryUri --output text
# CloudWatch Observability add-on = Container Insights metrics + Fluent Bit application logs.
aws eks create-addon --cluster-name "$CLUSTER" --addon-name amazon-cloudwatch-observability >/dev/null 2>&1 || true
aws eks wait addon-active --cluster-name "$CLUSTER" --addon-name amazon-cloudwatch-observability
kubectl get ns staging production
kubectl -n amazon-cloudwatch get ds
