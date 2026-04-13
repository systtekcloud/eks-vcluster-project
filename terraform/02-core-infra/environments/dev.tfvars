environment     = "dev"
project_name    = "eks-vcluster"
cluster_version = "1.35"
vpc_cidr        = "10.0.0.0/16"

system_node_instance_type = "t3.medium"
system_node_min_size      = 2
system_node_desired_size  = 2
system_node_max_size      = 3

karpenter_nodepool_cpu_limit = 10

gitlab_project_path = "eks-vcluster-platform/eks-vcluster"

argocd_version  = "9.5.0"
gitops_repo_url = "https://gitlab.com/eks-vcluster-platform/eks-vcluster.git"
