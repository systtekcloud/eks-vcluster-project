output "gitlab_ci_role_arn" {
  description = "ARN of the IAM Role for GitLab CI/CD OIDC authentication"
  value       = module.gitlab_oidc.role_arn
}

output "eksadmin_role_arn" {
  description = "ARN of the eksadmin IAM role — use in EKS access entry and update-kubeconfig"
  value       = aws_iam_role.eksadmin.arn
}
