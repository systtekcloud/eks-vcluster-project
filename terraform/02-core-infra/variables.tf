variable "region" {
  description = "AWS region for all resources"
  type        = string
  default     = "eu-west-1"
}

variable "ecr_account_id" {
  description = "AWS account ID for ECR"
  type        = string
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
  default     = "eks-vcluster"
}

variable "environment" {
  description = "Environment name (dev, staging, prod)"
  type        = string
  default     = "dev"
}

variable "tags" {
  description = "Common tags applied to all resources"
  type        = map(string)
  default     = {}
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "cluster_version" {
  description = "Kubernetes version for the EKS cluster"
  type        = string
  default     = "1.35"
}

variable "system_node_instance_type" {
  description = "EC2 instance type for the system managed node group"
  type        = string
  default     = "t3.medium"
}

variable "system_node_desired_size" {
  description = "Desired number of nodes in the system node group"
  type        = number
  default     = 2
}

variable "system_node_min_size" {
  description = "Minimum number of nodes in the system node group"
  type        = number
  default     = 2
}

variable "system_node_max_size" {
  description = "Maximum number of nodes in the system node group"
  type        = number
  default     = 3
}

variable "karpenter_version" {
  description = "Karpenter Helm chart version"
  type        = string
  default     = "1.11.1"
}

variable "karpenter_nodepool_cpu_limit" {
  description = "Maximum vCPUs that Karpenter can provision"
  type        = number
  default     = 10
}

variable "admin_role_arn" {
  description = "IAM role ARN to grant cluster-admin access via EKS access entry (eksadmin)"
  type        = string
}

variable "ci_role_arn" {
  description = "IAM role ARN for GitLab CI OIDC — output from 01-bootstrap"
  type        = string
}

variable "argocd_version" {
  description = "ArgoCD Helm chart version"
  type        = string
  default     = "7.7.0"
}

variable "gitops_repo_url" {
  description = "Git repository URL that ArgoCD will sync (this repo)"
  type        = string
}

variable "gitops_target_revision" {
  description = "Git branch or tag that ArgoCD will track (dev/pre/main per environment)"
  type        = string
  default     = "HEAD"
}

variable "gitops_repo_username" {
  description = "GitLab deploy token username for ArgoCD repo access"
  type        = string
}

variable "gitops_repo_token" {
  description = "GitLab deploy token or PAT for ArgoCD repo access"
  type        = string
  sensitive   = true
}
