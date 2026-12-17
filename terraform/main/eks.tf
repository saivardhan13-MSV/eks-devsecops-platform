module "eks" {
  #checkov:skip=CKV_TF_1:Public registry module pinned with a version constraint (standard practice); commit-hash pinning is overkill here.
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = var.cluster_name
  kubernetes_version = var.kubernetes_version

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  # Public API endpoint so `kubectl` works from a laptop; nodes stay in private subnets.
  endpoint_public_access = true

  # The identity that runs `make up` becomes cluster admin.
  enable_cluster_creator_admin_permissions = true

  addons = {
    vpc-cni = {
      before_compute = true
    }
    eks-pod-identity-agent = {
      before_compute = true
    }
    coredns    = {}
    kube-proxy = {}
    # Supplies CPU/memory metrics to the HPA (without it the HPA shows <unknown> and never scales).
    metrics-server = {}
  }

  eks_managed_node_groups = {
    default = {
      instance_types = [var.node_instance_type]
      min_size       = 2
      desired_size   = 2
      max_size       = 3
    }
  }
}
