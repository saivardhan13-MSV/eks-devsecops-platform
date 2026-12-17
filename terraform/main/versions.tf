# On-demand layer: VPC + EKS. Built by `make up`, destroyed by `make down`.
# State lives in the bootstrap bucket; the bucket name is passed at init time:
#   terraform init -backend-config="bucket=<state_bucket_name>"

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    key          = "main/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = "eks-devsecops-platform"
      ManagedBy = "terraform"
      Layer     = "main"
    }
  }
}
