# IAM for the AWS Load Balancer Controller, granted through EKS Pod Identity
# (no node-wide permissions, no IRSA annotations to manage).
module "lb_controller_pod_identity" {
  #checkov:skip=CKV_TF_1:Public registry module pinned with a version constraint (standard practice); commit-hash pinning is overkill here.
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "~> 2.0"

  name                            = "aws-lbc"
  attach_aws_lb_controller_policy = true

  associations = {
    this = {
      cluster_name    = module.eks.cluster_name
      namespace       = "kube-system"
      service_account = "aws-load-balancer-controller"
    }
  }
}
