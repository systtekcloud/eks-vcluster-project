output "cluster_name" {
  description = "Name of the EKS cluster"
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "Endpoint URL for the EKS API server"
  value       = module.eks.cluster_endpoint
}

output "cluster_certificate_authority" {
  description = "Base64 encoded certificate data for the cluster"
  value       = module.eks.cluster_certificate_authority
  sensitive   = true
}

output "kubeconfig_command" {
  description = "Command to configure kubectl assuming the eksadmin role"
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name} --role-arn ${var.admin_role_arn} --profile devops"
}

output "vpc_id" {
  description = "ID of the VPC"
  value       = module.vpc.vpc_id
}

output "karpenter_controller_role_arn" {
  description = "ARN of the Karpenter controller IAM role"
  value       = module.karpenter.controller_role_arn
}

output "argocd_namespace" {
  description = "Namespace where ArgoCD is installed"
  value       = module.argocd.namespace
}

output "aws_lbc_role_arn" {
  description = "ARN of the AWS Load Balancer Controller IRSA role"
  value       = module.eks.aws_lbc_role_arn
}

output "ebs_csi_role_arn" {
  description = "ARN of the EBS CSI driver IRSA role"
  value       = module.eks.ebs_csi_role_arn
}
