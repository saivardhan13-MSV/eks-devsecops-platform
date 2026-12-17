#!/usr/bin/env bash
# Shared settings for up.sh / down.sh / status.sh. Sourced, not executed.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export ROOT_DIR

export REGION="${REGION:-us-east-1}"
export CLUSTER_NAME="${CLUSTER_NAME:-eks-devsecops}"
export PROJECT_TAG="eks-devsecops-platform"

# Pinned Helm chart versions (bump deliberately, never float).
export LBC_CHART_VERSION="3.8.0"            # eks/aws-load-balancer-controller
export ARGOCD_CHART_VERSION="10.20.12"      # argo/argo-cd
export KPS_CHART_VERSION="96.6.0"           # prometheus-community/kube-prometheus-stack

log() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
die() { printf '\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

require() {
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || die "'$cmd' is not installed or not on PATH"
  done
}

# "-auto-approve" only when AUTO_APPROVE=1; otherwise Terraform asks before changing anything.
tf_approve_flag() {
  if [ "${AUTO_APPROVE:-0}" = "1" ]; then echo "-auto-approve"; fi
}

state_bucket() {
  terraform -chdir="$ROOT_DIR/terraform/bootstrap" output -raw state_bucket_name 2>/dev/null \
    || die "bootstrap outputs not found - run 'make bootstrap' first"
}

tf_main_init() {
  terraform -chdir="$ROOT_DIR/terraform/main" init -input=false -reconfigure \
    -backend-config="bucket=$(state_bucket)" >/dev/null
}

# Count ALBs/NLBs that the AWS Load Balancer Controller created for this cluster.
k8s_load_balancer_count() {
  aws resourcegroupstaggingapi get-resources --region "$REGION" \
    --resource-type-filters elasticloadbalancing:loadbalancer \
    --tag-filters "Key=elbv2.k8s.aws/cluster,Values=$CLUSTER_NAME" \
    --query 'length(ResourceTagMappingList)' --output text
}
