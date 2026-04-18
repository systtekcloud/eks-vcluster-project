variable "argocd_version" {
  description = "Version of the ArgoCD Helm chart"
  type        = string
}

variable "chart_path" {
  description = "Path to the platform-bootstrap app-of-apps chart"
  type        = string
}

variable "gitops_repo_url" {
  description = "Git repository URL the root Application syncs from"
  type        = string
}

variable "gitops_target_revision" {
  description = "Git revision the root Application tracks"
  type        = string
}
