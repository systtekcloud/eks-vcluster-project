variable "region" {
  description = "AWS region for all resources"
  type        = string
  default     = "eu-west-1"
}

variable "aws_profile" {
  description = "AWS CLI profile to use for authentication (optional)"
  type        = string
  default     = null
}

variable "aws_assume_role_arn" {
  description = "IAM Role ARN to assume for Terraform execution (optional)"
  type        = string
  default     = null
}

variable "project_name" {
  description = "Project name used for resource naming and tagging"
  type        = string
  default     = "eks-vcluster-platform"
}

variable "environment" {
  description = "Environment name (dev, staging, prod)"
  type        = string
  default     = "shared"
}

variable "tags" {
  description = "Common tags applied to all resources"
  type        = map(string)
  default     = {}
}

variable "gitlab_url" {
  description = "GitLab instance URL for OIDC federation"
  type        = string
  default     = "https://gitlab.com"
}

variable "gitlab_project_path" {
  description = "GitLab project path (e.g., group/project) for OIDC subject claim"
  type        = string
}

variable "admin_principal_arn" {
  description = "IAM user or role ARN allowed to assume the eksadmin role (e.g. arn:aws:iam::ACCOUNT:user/devops)"
  type        = string
}
