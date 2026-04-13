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

# -----------------------------------------------------------------------------
# eksadmin IAM Role
# Human admin role for EKS cluster access and local Terraform runs
# Assumed by the devops IAM user — referenced as EKS access entry in 02-core-infra
# -----------------------------------------------------------------------------
resource "aws_iam_role" "eksadmin" {
  name = "eksadmin"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { AWS = var.admin_principal_arn }
        Action    = "sts:AssumeRole"
      }
    ]
  })

  tags = local.common_tags
}

resource "aws_iam_role_policy" "eksadmin" {
  name = "EKSAdminAccess"
  role = aws_iam_role.eksadmin.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "EKSFullAccess"
        Effect   = "Allow"
        Action   = ["eks:*"]
        Resource = "*"
      },
      {
        Sid    = "TerraformState"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket",
          "s3:GetBucketLocation",
        ]
        Resource = [
          "arn:aws:s3:::${var.project_name}-tfstate",
          "arn:aws:s3:::${var.project_name}-tfstate/*",
        ]
      },
      {
        Sid      = "STSGetCallerIdentity"
        Effect   = "Allow"
        Action   = ["sts:GetCallerIdentity"]
        Resource = "*"
      }
    ]
  })
}

module "gitlab_oidc" {
  source = "../modules/gitlab-oidc"

  project_name        = var.project_name
  region              = var.region
  gitlab_url          = var.gitlab_url
  gitlab_project_path = var.gitlab_project_path
  tags                = local.common_tags
}
