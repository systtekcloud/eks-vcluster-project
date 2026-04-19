environment     = "dev"
project_name    = "eks-vcluster"
cluster_version = "1.35"
vpc_cidr        = "10.0.0.0/16"

ecr_account_id = "899237616120"

system_node_instance_type = "t3.medium"
system_node_min_size      = 2
system_node_desired_size  = 2
system_node_max_size      = 3

karpenter_nodepool_cpu_limit = 10

admin_role_arn = "arn:aws:iam::899237616120:role/eksadmin"
ci_role_arn    = "arn:aws:iam::899237616120:role/eks-vcluster-platform-gitlab-ci"

argocd_version         = "9.5.0"
gitops_repo_url        = "https://gitlab.com/eks-vcluster-platform/gitops-base-platform.git"
gitops_target_revision = "HEAD"


# LBC
aws_lbc_chart_version = "3.2.1"

# Karpenter
karpenter_version = "1.11.1"
