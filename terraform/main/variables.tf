variable "region" {
  description = "AWS region."
  type        = string
  default     = "us-east-1"
}

variable "cluster_name" {
  description = "EKS cluster name (also used to name the VPC)."
  type        = string
  default     = "eks-devsecops"
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version. Keep on a version in EKS standard support."
  type        = string
  default     = "1.35"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "node_instance_type" {
  description = "EC2 instance type for the managed node group. c7i-flex.large (2 vCPU, 4 GiB) also works on AWS Free plan accounts, which reject t3.medium."
  type        = string
  default     = "c7i-flex.large"
}
