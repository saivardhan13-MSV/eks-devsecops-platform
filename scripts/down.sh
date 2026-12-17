#!/usr/bin/env bash
# Tear down the on-demand environment. Never touches terraform/bootstrap.
#
# Order matters: the ALB is created by Kubernetes (not Terraform). If the VPC is destroyed while
# that ALB still exists, `terraform destroy` hangs on subnets/security groups. So we delete the
# Kubernetes resources first, wait until AWS confirms the load balancer is gone, then destroy.
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname "$0")/common.sh"

require terraform aws kubectl helm

if aws eks describe-cluster --region "$REGION" --name "$CLUSTER_NAME" >/dev/null 2>&1; then
  aws eks update-kubeconfig --region "$REGION" --name "$CLUSTER_NAME" >/dev/null

  log "1/4 Removing the app (Argo CD Application cascades to everything it deployed)"
  kubectl -n argocd delete application eks-devsecops-platform --ignore-not-found --wait=true --timeout=5m || true
  kubectl -n app delete ingress --all --ignore-not-found --wait=true --timeout=5m || true

  log "2/4 Waiting for Kubernetes-created load balancers to be deleted (up to 10 minutes)"
  vpc_id="$(project_vpc_id)"
  remaining=""
  for _ in $(seq 1 60); do
    remaining="$(k8s_load_balancer_count "$vpc_id")"
    [ "$remaining" = "0" ] && break
    echo "  $remaining load balancer(s) still deleting..."
    sleep 10
  done
  [ "$remaining" = "0" ] || die "load balancers still exist; check the EC2 console, then re-run 'make down'"

  log "3/4 Uninstalling platform Helm releases"
  helm uninstall argocd -n argocd --ignore-not-found || true
  helm uninstall kube-prometheus-stack -n monitoring --ignore-not-found || true
  helm uninstall aws-load-balancer-controller -n kube-system --ignore-not-found || true
else
  log "Cluster $CLUSTER_NAME not found; skipping Kubernetes cleanup"
fi

log "4/4 Terraform destroy (VPC + EKS)"
tf_main_init
# shellcheck disable=SC2046
terraform -chdir="$ROOT_DIR/terraform/main" destroy -input=false $(tf_approve_flag)

log "Done. Run 'make status' to confirm nothing billable is left."
