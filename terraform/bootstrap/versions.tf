# Bootstrap layer: created once, kept permanently (costs cents per month).
# Uses LOCAL state on purpose: it creates the S3 bucket that every other layer stores its state in.

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = "eks-devsecops-platform"
      ManagedBy = "terraform"
      Layer     = "bootstrap"
    }
  }
}
