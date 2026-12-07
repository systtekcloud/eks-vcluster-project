variable "project_name" {
  description = "Project name for resource naming"
  type        = string
}

variable "region" {
  description = "AWS region"
  type        = string
}

variable "gitlab_url" {
  description = "GitLab instance URL"
  type        = string
  default     = "https://gitlab.com"
}

variable "gitlab_project_path" {
  description = "GitLab project path for OIDC subject claim (e.g., group/project)"
  type        = string
}

variable "tags" {
  description = "Common tags for all resources"
  type        = map(string)
  default     = {}
}

variable "workload_prefix" {
  description = "Name prefix of the IAM roles CI may manage (project_name of 02-core-infra)"
  type        = string
  default     = "eks-vcluster"
}

variable "deploy_branches" {
  description = "Branches allowed to assume the CI role"
  type        = list(string)
  default     = ["main", "pre", "dev"]
}
