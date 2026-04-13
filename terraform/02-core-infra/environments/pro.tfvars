environment     = "pro"
project_name    = "eks-vcluster"
cluster_version = "1.34"
vpc_cidr        = "10.2.0.0/16"

ecr_account_id = "899237616120"

system_node_instance_type = "m5.large"
system_node_min_size      = 3
system_node_desired_size  = 3
system_node_max_size      = 10

karpenter_nodepool_cpu_limit = 50

admin_role_arn = "arn:aws:iam::899237616120:role/eksadmin"
ci_role_arn    = "arn:aws:iam::899237616120:role/eks-vcluster-platform-gitlab-ci"

argocd_version         = "9.5.0"
gitops_repo_url        = "https://gitlab.com/eks-vcluster-platform/eks-vcluster.git"
gitops_target_revision = "main"
