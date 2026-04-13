provider "aws" {
  region  = var.region
  profile = var.aws_profile

  dynamic "assume_role" {
    for_each = var.aws_assume_role_arn != null ? [1] : []
    content {
      role_arn = var.aws_assume_role_arn
    }
  }

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}

data "aws_ecr_authorization_token" "token" {
  registry_id = var.ecr_account_id
}

provider "kubernetes" {
  host                   = module.eks.cluster_endpoint
  cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority)

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", module.eks.cluster_name, "--region", var.region]
  }
}

provider "helm" {
  kubernetes = {
    host                   = module.eks.cluster_endpoint
    cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority)

    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", module.eks.cluster_name, "--region", var.region]
    }
  }

  registries = [
    {
      url      = "oci://${var.ecr_account_id}.dkr.ecr.eu-west-1.amazonaws.com"
      username = data.aws_ecr_authorization_token.token.user_name
      password = data.aws_ecr_authorization_token.token.password
    }
  ]
}

provider "kubectl" {
  host                   = module.eks.cluster_endpoint
  cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority)
  load_config_file       = false

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", module.eks.cluster_name, "--region", var.region]
  }
}

# -----------------------------------------------------------------------------
# Locals
# -----------------------------------------------------------------------------
locals {
  cluster_name = "${var.project_name}-${var.environment}"

  common_tags = merge(var.tags, {
    Project     = var.project_name
    Environment = var.environment
  })
}

# -----------------------------------------------------------------------------
# VPC
# -----------------------------------------------------------------------------
module "vpc" {
  source = "../modules/vpc"

  vpc_cidr     = var.vpc_cidr
  project_name = var.project_name
  cluster_name = local.cluster_name
  tags         = local.common_tags
}

# -----------------------------------------------------------------------------
# EKS Cluster
# -----------------------------------------------------------------------------
module "eks" {
  source = "../modules/eks"

  project_name    = var.project_name
  cluster_name    = local.cluster_name
  cluster_version = var.cluster_version

  vpc_id             = module.vpc.vpc_id
  public_subnet_ids  = module.vpc.public_subnet_ids
  private_subnet_ids = module.vpc.private_subnet_ids

  system_node_instance_type = var.system_node_instance_type
  system_node_desired_size  = var.system_node_desired_size
  system_node_min_size      = var.system_node_min_size
  system_node_max_size      = var.system_node_max_size

  admin_role_arn = var.admin_role_arn
  ci_role_arn    = var.ci_role_arn

  tags = local.common_tags
}

# -----------------------------------------------------------------------------
# Karpenter (IAM + SQS + EventBridge + Helm)
# -----------------------------------------------------------------------------
module "karpenter" {
  source = "../modules/karpenter"

  project_name      = var.project_name
  region            = var.region
  cluster_name      = module.eks.cluster_name
  cluster_endpoint  = module.eks.cluster_endpoint
  oidc_provider_arn = module.eks.oidc_provider_arn
  oidc_provider_url = module.eks.oidc_provider_url
  node_role_arn     = module.eks.node_role_arn
  karpenter_version = var.karpenter_version

  tags = local.common_tags
}

# -----------------------------------------------------------------------------
# ArgoCD — único helm_release gestionado por Terraform
# Bootstrapea todo el stack de plataforma via App of Apps
# -----------------------------------------------------------------------------
resource "helm_release" "argocd" {
  name             = "argocd"
  namespace        = "argo"
  create_namespace = true
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.argocd_version
  wait             = true
  timeout          = 600

  values = [
    yamlencode({
      server = {
        service = {
          type = "ClusterIP"
        }
      }
      configs = {
        params = {
          "server.insecure" = true
        }
        repositories = {
          gitlab-repo = {
            url      = var.gitops_repo_url
            username = var.gitops_repo_username
            password = var.gitops_repo_token
            type     = "git"
          }
        }
      }
    })
  ]

  depends_on = [module.eks]
}

# ArgoCD App of Apps — desplegado via chart local
resource "helm_release" "argocd_app_of_apps" {
  name             = "platform-bootstrap"
  namespace        = "argo"
  create_namespace = false
  chart            = "${path.module}/../../charts/platform-bootstrap/argo-apps"
  wait             = false

  set = [
    {
      name  = "application.repoURL"
      value = var.gitops_repo_url
    },
    {
      name  = "application.targetRevision"
      value = var.gitops_target_revision
    }
  ]

  depends_on = [helm_release.argocd]
}
