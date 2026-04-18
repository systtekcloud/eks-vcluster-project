variable "cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
}

variable "region" {
  description = "AWS region"
  type        = string
}

variable "vpc_id" {
  description = "ID of the VPC where the cluster lives"
  type        = string
}

variable "aws_lbc_role_arn" {
  description = "ARN of the IRSA role for the AWS Load Balancer Controller"
  type        = string
}

variable "aws_lbc_chart_version" {
  description = "Version of the aws-load-balancer-controller Helm chart"
  type        = string
  default     = "1.13.0"
}

variable "ebs_csi_addon_ready" {
  description = "Dependency handle to ensure the EBS CSI driver addon is installed before applying the default StorageClass"
  type        = any
  default     = null
}
