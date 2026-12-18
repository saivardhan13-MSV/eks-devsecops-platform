data "aws_caller_identity" "current" {}

locals {
  account_id   = data.aws_caller_identity.current.account_id
  state_bucket = "eks-devsecops-tfstate-${local.account_id}"
}

# -----------------------------------------------------------------------------
# Remote state bucket for terraform/main (S3 native locking, no DynamoDB needed)
# -----------------------------------------------------------------------------
resource "aws_s3_bucket" "state" {
  #checkov:skip=CKV_AWS_144:Cross-region replication is unnecessary for a single-region portfolio project.
  #checkov:skip=CKV_AWS_18:Access logging for the state bucket is out of scope (cost/simplicity).
  #checkov:skip=CKV_AWS_145:SSE-S3 (AES256) is sufficient; a customer-managed KMS key adds cost.
  #checkov:skip=CKV2_AWS_62:Event notifications are not needed for a state bucket.
  bucket = local.state_bucket

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    id     = "expire-old-state-versions"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration {
      noncurrent_days = 30
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

# -----------------------------------------------------------------------------
# ECR repository (kept between demos so CI can push images with no cluster up)
# -----------------------------------------------------------------------------
resource "aws_ecr_repository" "app" {
  #checkov:skip=CKV_AWS_136:AES256 encryption is sufficient; KMS adds cost without benefit here.
  name                 = var.ecr_repository_name
  image_tag_mutability = "IMMUTABLE"
  force_delete         = false

  image_scanning_configuration {
    scan_on_push = true
  }
}

resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep only the 20 most recent images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 20
      }
      action = { type = "expire" }
    }]
  })
}

# -----------------------------------------------------------------------------
# GitHub Actions -> AWS via OIDC (no long-lived access keys anywhere)
# -----------------------------------------------------------------------------
# An AWS account can hold only one provider for this URL. Create it, or reuse an existing one
# (set create_github_oidc_provider = false when another project already created it).
resource "aws_iam_openid_connect_provider" "github" {
  count          = var.create_github_oidc_provider ? 1 : 0
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 0 : 1
  url   = "https://token.actions.githubusercontent.com"
}

locals {
  github_oidc_provider_arn = var.create_github_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : data.aws_iam_openid_connect_provider.github[0].arn
}

locals {
  github_owner_ref = var.github_owner_id == null ? "${var.github_owner}@*" : "${var.github_owner}@${var.github_owner_id}"
  github_repo_ref  = var.github_repo_id == null ? "${var.github_repo}@*" : "${var.github_repo}@${var.github_repo_id}"
  github_subjects = [
    "repo:${var.github_owner}/${var.github_repo}:*",
    "repo:${local.github_owner_ref}/${local.github_repo_ref}:*",
  ]
}

data "aws_iam_policy_document" "github_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.github_oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Only workflows from THIS repository may assume the role. GitHub's
    # subject claim now carries immutable IDs (repo:owner@<id>/repo@<id>:...);
    # pinning them means a deleted-and-recreated repo with the same name can't
    # reuse this role. The plain name format is kept for older tokens.
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = local.github_subjects
    }
  }
}

resource "aws_iam_role" "github_actions" {
  name                 = "github-actions-eks-devsecops"
  assume_role_policy   = data.aws_iam_policy_document.github_trust.json
  max_session_duration = 3600
}

# Read-only access so CI can run `terraform plan` (CI never applies).
resource "aws_iam_role_policy_attachment" "readonly" {
  role       = aws_iam_role.github_actions.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

data "aws_iam_policy_document" "github_ci" {
  statement {
    sid       = "EcrAuth"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid = "EcrPushThisRepoOnly"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:CompleteLayerUpload",
      "ecr:GetDownloadUrlForLayer",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
    ]
    resources = [aws_ecr_repository.app.arn]
  }

  statement {
    sid       = "StateBucketList"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.state.arn]
  }

  # Plan reads state and writes/removes the native lock file (*.tflock).
  statement {
    sid       = "StateObjects"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.state.arn}/*"]
  }
}

resource "aws_iam_role_policy" "github_ci" {
  name   = "ci-ecr-push-and-state"
  role   = aws_iam_role.github_actions.id
  policy = data.aws_iam_policy_document.github_ci.json
}

# -----------------------------------------------------------------------------
# Cost guardrail: email when spend approaches the monthly limit
# -----------------------------------------------------------------------------
resource "aws_budgets_budget" "monthly" {
  name         = "eks-devsecops-monthly"
  budget_type  = "COST"
  limit_amount = tostring(var.monthly_budget_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  # Only this project's spend (resources carry Project=eks-devsecops-platform via default_tags),
  # so other workloads in the same account do not trigger alerts.
  # The "Project" tag must be activated once as a cost allocation tag (see README).
  cost_filter {
    name   = "TagKeyValue"
    values = ["user:Project$eks-devsecops-platform"]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.alert_email]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [var.alert_email]
  }
}
