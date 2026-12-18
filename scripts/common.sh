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

# Reads bootstrap's local state. TF_DATA_DIR is cleared so a value meant for the main layer
# (e.g. a short path to dodge Windows path limits) doesn't redirect this read.
state_bucket() {
  TF_DATA_DIR="" terraform -chdir="$ROOT_DIR/terraform/bootstrap" output -raw state_bucket_name 2>/dev/null \
    || die "bootstrap outputs not found - run 'make bootstrap' first"
}

tf_main_init() {
  local bucket
  # Assign separately: a failing $(...) inside an argument list would not stop the script.
  bucket="$(state_bucket)" || exit 1
  terraform -chdir="$ROOT_DIR/terraform/main" init -input=false -reconfigure \
    -backend-config="bucket=${bucket}" >/dev/null
}

# Count load balancers in the cluster's VPC. Uses the ELB API directly (strongly consistent);
# the Resource Groups Tagging API can keep listing a deleted ALB for minutes.
# Usage: k8s_load_balancer_count <vpc-id>   (empty VPC id -> 0, nothing to check)
k8s_load_balancer_count() {
  local vpc_id="${1:-}"
  if [ -z "$vpc_id" ]; then echo 0; return; fi
  aws elbv2 describe-load-balancers --region "$REGION" \
    --query "length(LoadBalancers[?VpcId=='${vpc_id}'])" --output text
}

# VPC id of the on-demand environment, found by tag (empty if it does not exist).
project_vpc_id() {
  aws ec2 describe-vpcs --region "$REGION" \
    --filters "Name=tag:Project,Values=$PROJECT_TAG" "Name=tag:Name,Values=$CLUSTER_NAME" \
    --query 'Vpcs[0].VpcId' --output text | sed 's/^None$//'
}
