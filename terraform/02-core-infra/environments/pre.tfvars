environment     = "pre"
cluster_version = "1.35"
vpc_cidr        = "10.1.0.0/16"

system_node_instance_type = "t3.large"
system_node_min_size      = 2
system_node_desired_size  = 2
system_node_max_size      = 5

karpenter_nodepool_cpu_limit = 20

gitlab_project_path = "systtekcloud/eks-monitoring-cluster"

argocd_version  = "7.7.0"
gitops_repo_url = "https://gitlab.com/systtekcloud/eks-monitoring-cluster.git"
