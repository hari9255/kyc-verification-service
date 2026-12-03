#!/usr/bin/env bash
# One-time AWS setup for keyless GitHub Actions (run by an admin; the lab user is denied
# iam:CreateOpenIDConnectProvider and iam:PutRolePolicy in the Simplilearn lab account).
# Creates: GitHub OIDC provider, role kyc-github-actions (trusted only by this repo's main
# branch and its staging/production environments), least-privilege ECR + EKS permissions,
# and an EKS access entry limited to the staging and production namespaces.
set -euo pipefail
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
REGION=us-east-1; REPO=hari9255/kyc-verification-service; CLUSTER=ask-private-eks-kyc; ROLE=kyc-github-actions

aws iam create-open-id-connect-provider --url https://token.actions.githubusercontent.com --client-id-list sts.amazonaws.com

cat > /tmp/trust.json <<EOF
{"Version":"2012-10-17","Statement":[{"Effect":"Allow",
  "Principal":{"Federated":"arn:aws:iam::${ACCOUNT}:oidc-provider/token.actions.githubusercontent.com"},
  "Action":"sts:AssumeRoleWithWebIdentity",
  "Condition":{"StringEquals":{"token.actions.githubusercontent.com:aud":"sts.amazonaws.com"},
    "StringLike":{"token.actions.githubusercontent.com:sub":[
      "repo:${REPO}:ref:refs/heads/main",
      "repo:${REPO}:environment:staging",
      "repo:${REPO}:environment:production"]}}}]}
EOF
aws iam create-role --role-name $ROLE --assume-role-policy-document file:///tmp/trust.json

cat > /tmp/perms.json <<EOF
{"Version":"2012-10-17","Statement":[
  {"Effect":"Allow","Action":"ecr:GetAuthorizationToken","Resource":"*"},
  {"Effect":"Allow","Action":["ecr:BatchCheckLayerAvailability","ecr:InitiateLayerUpload","ecr:UploadLayerPart",
     "ecr:CompleteLayerUpload","ecr:PutImage","ecr:BatchGetImage"],
   "Resource":"arn:aws:ecr:${REGION}:${ACCOUNT}:repository/kyc-verification-service"},
  {"Effect":"Allow","Action":"eks:DescribeCluster","Resource":"arn:aws:eks:${REGION}:${ACCOUNT}:cluster/${CLUSTER}"}]}
EOF
aws iam put-role-policy --role-name $ROLE --policy-name kyc-ci-least-privilege --policy-document file:///tmp/perms.json

ROLE_ARN=arn:aws:iam::${ACCOUNT}:role/${ROLE}
aws eks create-access-entry --cluster-name $CLUSTER --principal-arn $ROLE_ARN
aws eks associate-access-policy --cluster-name $CLUSTER --principal-arn $ROLE_ARN \
  --policy-arn arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy \
  --access-scope type=namespace,namespaces=staging,production

echo "Set the GitHub repo variable:  gh variable set AWS_ROLE_ARN --body $ROLE_ARN"
