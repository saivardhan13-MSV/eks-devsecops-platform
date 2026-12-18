variable "region" {
  description = "AWS region for all resources."
  type        = string
  default     = "us-east-1"
}

variable "github_owner" {
  description = "GitHub user or organization that owns the repository (used to scope the OIDC trust)."
  type        = string
}

variable "github_repo" {
  description = "GitHub repository name allowed to assume the CI role."
  type        = string
  default     = "eks-devsecops-platform"
}

variable "github_owner_id" {
  description = "Numeric GitHub owner ID, pinned in the OIDC subject (gh api users/<owner> --jq .id). Null matches any ID."
  type        = string
  default     = null
}

variable "github_repo_id" {
  description = "Numeric GitHub repository ID, pinned in the OIDC subject (gh api repos/<owner>/<repo> --jq .id). Null matches any ID."
  type        = string
  default     = null
}

variable "alert_email" {
  description = "Email address that receives AWS Budget alerts."
  type        = string
}

variable "monthly_budget_usd" {
  description = "Monthly cost alert threshold in USD."
  type        = number
  default     = 20
}

variable "ecr_repository_name" {
  description = "Name of the ECR repository for the application image."
  type        = string
  default     = "eks-devsecops-platform"
}

variable "create_github_oidc_provider" {
  description = "Create the GitHub Actions OIDC provider. Set false if the account already has one (only one is allowed per account)."
  type        = bool
  default     = true
}
