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

locals {
  common_tags = merge(var.tags, {
    Project     = var.project_name
    Environment = var.environment
  })
}

module "gitlab_oidc" {
  source = "../modules/gitlab-oidc"

  project_name        = var.project_name
  region              = var.region
  gitlab_url          = var.gitlab_url
  gitlab_project_path = var.gitlab_project_path
  tfstate_bucket      = var.tfstate_bucket
  tags                = local.common_tags
}
