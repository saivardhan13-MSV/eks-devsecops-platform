output "state_bucket_name" {
  description = "S3 bucket holding Terraform state for terraform/main."
  value       = aws_s3_bucket.state.bucket
}

output "github_actions_role_arn" {
  description = "Set as the GitHub repository variable AWS_ROLE_ARN."
  value       = aws_iam_role.github_actions.arn
}

output "ecr_repository_url" {
  description = "Set as the GitHub repository variable ECR_REPOSITORY_URL."
  value       = aws_ecr_repository.app.repository_url
}
