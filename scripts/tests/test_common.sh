#!/usr/bin/env bash
# Tests for scripts/common.sh helpers. Uses a fake `aws` on PATH that records its arguments.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
fake_bin="$(mktemp -d)"
trap 'rm -rf "$fake_bin"' EXIT

cat > "$fake_bin/aws" <<'FAKE'
#!/usr/bin/env bash
echo "$*" >> "$AWS_CALLS"
echo 0
FAKE
chmod +x "$fake_bin/aws"
export AWS_CALLS="$fake_bin/calls"
export PATH="$fake_bin:$PATH"

# shellcheck source=scripts/common.sh
source "$here/../common.sh"

fail() { echo "FAIL: $*"; exit 1; }

# test: load balancers are counted with the strongly consistent ELB API, scoped to the cluster VPC
: > "$AWS_CALLS"
count="$(k8s_load_balancer_count vpc-123)"
[ "$count" = "0" ] || fail "expected count 0, got '$count'"
grep -q "elbv2 describe-load-balancers" "$AWS_CALLS" || fail "must use elbv2 describe-load-balancers, got: $(cat "$AWS_CALLS")"
grep -q "vpc-123" "$AWS_CALLS" || fail "must filter by the VPC id, got: $(cat "$AWS_CALLS")"
grep -q "resourcegroupstaggingapi" "$AWS_CALLS" && fail "must not use the eventually consistent tagging API"

# test: an empty VPC id (cluster already gone) reports 0 without calling AWS
: > "$AWS_CALLS"
count="$(k8s_load_balancer_count "")"
[ "$count" = "0" ] || fail "expected 0 for empty VPC id, got '$count'"
[ ! -s "$AWS_CALLS" ] || fail "should not call aws for empty VPC id"

echo "PASS: scripts/tests/test_common.sh"
