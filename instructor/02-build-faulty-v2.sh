#!/usr/bin/env bash
# Instructor pre-setup: builds the faulty v2 image and pushes it to ECR with tag v2.
# v2 = the reference solution code + instructor/faulty-v2/screening.py (slow, ~40% HTTP 500).
# Its unit tests still pass, because the tests stub out the screening call.
# Usage: bash instructor/02-build-faulty-v2.sh <path-to-solution-repo>
set -euo pipefail
SRC=${1:?path to the solution repo (with the optimized Dockerfile)}
HERE=$(cd "$(dirname "$0")" && pwd)
ACCOUNT=$(aws sts get-caller-identity --query Account --output text); REGION=${REGION:-us-east-1}
ECR=$ACCOUNT.dkr.ecr.$REGION.amazonaws.com; REPO=${REPO:-kyc-verification-service}
WORK=$(mktemp -d); cp -r "$SRC"/. "$WORK"/; cp "$HERE/faulty-v2/screening.py" "$WORK/app/screening.py"
aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "$ECR"
docker build -q --build-arg APP_VERSION=v2 -t "$ECR/$REPO:v2" "$WORK"
docker push -q "$ECR/$REPO:v2"
rm -rf "$WORK"
echo "Pushed $ECR/$REPO:v2"
