environment     = "pro"
project_name    = "eks-vcluster"
cluster_version = "1.34"
vpc_cidr        = "10.2.0.0/16"

system_node_instance_type = "m5.large"
system_node_min_size      = 3
system_node_desired_size  = 3
system_node_max_size      = 10

karpenter_nodepool_cpu_limit = 50

gitlab_project_path = "eks-vcluster-platform/eks-vcluster"

argocd_version  = "9.5.0"
gitops_repo_url = "https://gitlab.com/eks-vcluster-platform/eks-vcluster.git"
