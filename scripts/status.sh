#!/usr/bin/env bash
# Report whether anything that costs real money (EKS, NAT gateway, load balancers) is running.
set -euo pipefail
# shellcheck source=scripts/common.sh
source "$(dirname "$0")/common.sh"

require aws

billable=0

if aws eks describe-cluster --region "$REGION" --name "$CLUSTER_NAME" >/dev/null 2>&1; then
  echo "EKS cluster:        $CLUSTER_NAME is RUNNING"
  billable=1
else
  echo "EKS cluster:        none"
fi

nat_count="$(aws ec2 describe-nat-gateways --region "$REGION" \
  --filter "Name=tag:Project,Values=$PROJECT_TAG" "Name=state,Values=pending,available" \
  --query 'length(NatGateways)' --output text)"
echo "NAT gateways:       $nat_count"
[ "$nat_count" = "0" ] || billable=1

lb_count="$(k8s_load_balancer_count "$(project_vpc_id)")"
echo "Load balancers:     $lb_count"
[ "$lb_count" = "0" ] || billable=1

echo
if [ "$billable" = "0" ]; then
  echo "Nothing billable running (only the near-free bootstrap layer remains)."
else
  echo "Billable resources are RUNNING. Run 'make down' when finished."
fi
