output "cluster_name" {
  description = "EKS cluster name."
  value       = module.eks.cluster_name
}

output "region" {
  description = "AWS region."
  value       = var.region
}

output "vpc_id" {
  description = "VPC ID (needed by the AWS Load Balancer Controller)."
  value       = module.vpc.vpc_id
}

output "lb_controller_role_arn" {
  description = "IAM role used by the AWS Load Balancer Controller via Pod Identity."
  value       = module.lb_controller_pod_identity.iam_role_arn
}
