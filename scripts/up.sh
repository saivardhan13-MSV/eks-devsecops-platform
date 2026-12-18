#!/usr/bin/env bash
# Build the on-demand environment: VPC + EKS, then the in-cluster platform (LB controller,
# monitoring, Argo CD) and finally the Argo CD Application that deploys the app from Git.
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname "$0")/common.sh"

require terraform aws kubectl helm

# GitHub repo that Argo CD watches. Defaults to this checkout's "origin" remote.
if [ -z "${GITHUB_OWNER:-}" ] || [ -z "${GITHUB_REPO:-}" ]; then
  origin="$(git -C "$ROOT_DIR" remote get-url origin 2>/dev/null || true)"
  [ -n "$origin" ] || die "set GITHUB_OWNER and GITHUB_REPO, or add a git 'origin' remote"
  slug="$(printf '%s' "$origin" | sed -E 's#(\.git)?$##; s#^.*github\.com[:/]##')"
  GITHUB_OWNER="${GITHUB_OWNER:-${slug%%/*}}"
  GITHUB_REPO="${GITHUB_REPO:-${slug##*/}}"
fi

log "1/6 Terraform: VPC + EKS (takes ~15 minutes)"
tf_main_init
# shellcheck disable=SC2046
terraform -chdir="$ROOT_DIR/terraform/main" apply -input=false $(tf_approve_flag)

vpc_id="$(terraform -chdir="$ROOT_DIR/terraform/main" output -raw vpc_id)"

log "2/6 kubeconfig"
aws eks update-kubeconfig --region "$REGION" --name "$CLUSTER_NAME"
kubectl get nodes

log "3/6 Helm repositories"
helm repo add eks https://aws.github.io/eks-charts >/dev/null
helm repo add argo https://argoproj.github.io/argo-helm >/dev/null
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
helm repo update >/dev/null

log "4/6 AWS Load Balancer Controller"
helm upgrade --install aws-load-balancer-controller eks/aws-load-balancer-controller \
  --version "$LBC_CHART_VERSION" --namespace kube-system \
  --set clusterName="$CLUSTER_NAME" \
  --set region="$REGION" \
  --set vpcId="$vpc_id" \
  --set serviceAccount.create=true \
  --set serviceAccount.name=aws-load-balancer-controller \
  --wait --timeout 10m

log "5/6 Monitoring (Prometheus + Grafana)"
helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
  --version "$KPS_CHART_VERSION" --namespace monitoring --create-namespace \
  -f "$ROOT_DIR/monitoring/values.yaml" --wait --timeout 15m
kubectl apply -f "$ROOT_DIR/monitoring/dashboard-configmap.yaml"

log "6/6 Argo CD + application"
helm upgrade --install argocd argo/argo-cd \
  --version "$ARGOCD_CHART_VERSION" --namespace argocd --create-namespace \
  --wait --timeout 10m
sed -e "s#GITHUB_OWNER#${GITHUB_OWNER}#; s#GITHUB_REPO#${GITHUB_REPO}#" \
  "$ROOT_DIR/argocd/application.yaml" | kubectl apply -f -

log "Waiting for the application load balancer (up to 5 minutes)"
host=""
for _ in $(seq 1 60); do
  host="$(kubectl -n app get ingress eks-devsecops-platform \
    -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || true)"
  [ -n "$host" ] && break
  sleep 5
done

if [ -n "$host" ]; then app_url="http://$host"; else app_url="(ALB still provisioning: kubectl -n app get ingress)"; fi

cat <<EOF

Environment is up.
  App:        ${app_url}
  Argo CD:    kubectl -n argocd port-forward svc/argocd-server 8080:443   -> https://localhost:8080
              user: admin  password: kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
  Grafana:    kubectl -n monitoring port-forward svc/kube-prometheus-stack-grafana 3000:80 -> http://localhost:3000
              user: admin  password: kubectl -n monitoring get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' | base64 -d

Remember: 'make down' when you are finished. This environment costs money every hour it runs.
EOF
