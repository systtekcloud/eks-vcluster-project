output "gitlab_ci_role_arn" {
  description = "ARN of the IAM Role for GitLab CI/CD OIDC authentication"
  value       = module.gitlab_oidc.role_arn
}
