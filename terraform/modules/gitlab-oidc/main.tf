# -----------------------------------------------------------------------------
# GitLab OIDC Module
# Creates IAM OIDC Identity Provider for GitLab and a CI/CD IAM Role
# Pipelines authenticate via id_tokens (JWT) — no static credentials needed
# -----------------------------------------------------------------------------

# -----------------------------------------------------------------------------
# OIDC Identity Provider for GitLab
# -----------------------------------------------------------------------------
data "tls_certificate" "gitlab" {
  url = var.gitlab_url
}

resource "aws_iam_openid_connect_provider" "gitlab" {
  url             = var.gitlab_url
  client_id_list  = [var.gitlab_url]
  thumbprint_list = [data.tls_certificate.gitlab.certificates[0].sha1_fingerprint]

  tags = merge(var.tags, {
    Name = "${var.project_name}-gitlab-oidc"
  })
}

# -----------------------------------------------------------------------------
# IAM Role for GitLab CI/CD
# Trust policy restricts to specific project + branch
# -----------------------------------------------------------------------------
# Solo las ramas de despliegue pueden asumir el rol (marcarlas como protegidas en GitLab).
# La escritura IAM está acotada a los roles de workload y exige permissions boundary.
# Riesgo residual: ec2/eks/kms/logs siguen siendo amplios.
# -----------------------------------------------------------------------------
data "aws_caller_identity" "current" {}

locals {
  oidc_host    = replace(var.gitlab_url, "https://", "")
  iam_arn      = "arn:aws:iam::${data.aws_caller_identity.current.account_id}"
  boundary_arn = "${local.iam_arn}:policy/${var.workload_prefix}-workload-boundary"
}

# Tope máximo de permisos de los roles que crea CI: no pueden tocar IAM ni asumir otros roles.
resource "aws_iam_policy" "workload_boundary" {
  name = "${var.workload_prefix}-workload-boundary"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "AllowByDefault"
        Effect   = "Allow"
        Action   = "*"
        Resource = "*"
      },
      {
        Sid    = "DenyPrivilegeEscalation"
        Effect = "Deny"
        Action = [
          "iam:CreateUser",
          "iam:CreateRole",
          "iam:CreateAccessKey",
          "iam:CreateLoginProfile",
          "iam:UpdateLoginProfile",
          "iam:AttachUserPolicy",
          "iam:PutUserPolicy",
          "iam:AttachGroupPolicy",
          "iam:PutGroupPolicy",
          "iam:AddUserToGroup",
          "iam:AttachRolePolicy",
          "iam:PutRolePolicy",
          "iam:UpdateAssumeRolePolicy",
          "iam:CreatePolicy",
          "iam:CreatePolicyVersion",
          "iam:SetDefaultPolicyVersion",
          "iam:PutRolePermissionsBoundary",
          "iam:DeleteRolePermissionsBoundary",
          "iam:CreateOpenIDConnectProvider",
          "iam:UpdateOpenIDConnectProviderThumbprint",
          "iam:AddClientIDToOpenIDConnectProvider",
          "sts:AssumeRole",
          "organizations:*",
          "account:*",
        ]
        Resource = "*"
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role" "gitlab_ci" {
  name = "${var.project_name}-gitlab-ci"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Federated = aws_iam_openid_connect_provider.gitlab.arn
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "${local.oidc_host}:aud" = var.gitlab_url
            "${local.oidc_host}:sub" = [
              for branch in var.deploy_branches :
              "project_path:${var.gitlab_project_path}:ref_type:branch:ref:${branch}"
            ]
          }
        }
      }
    ]
  })

  max_session_duration = 3600

  tags = var.tags
}

# -----------------------------------------------------------------------------
# IAM Policies for CI/CD operations
# Scoped to the minimum permissions needed
# -----------------------------------------------------------------------------
resource "aws_iam_role_policy" "gitlab_ci_eks" {
  name = "EKSAccess"
  role = aws_iam_role.gitlab_ci.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "EKSCluster"
        Effect = "Allow"
        Action = [
          "eks:DescribeCluster",
          "eks:ListClusters",
          "eks:AccessKubernetesApi",
        ]
        Resource = "*"
      },
    ]
  })
}

resource "aws_iam_role_policy" "gitlab_ci_terraform" {
  name = "TerraformAccess"
  role = aws_iam_role.gitlab_ci.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "S3Backend"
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
        Sid    = "EC2Networking"
        Effect = "Allow"
        Action = [
          "ec2:*",
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            "aws:RequestedRegion" = var.region
          }
        }
      },
      {
        Sid    = "EKSManagement"
        Effect = "Allow"
        Action = [
          "eks:*",
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            "aws:RequestedRegion" = var.region
          }
        }
      },
      {
        Sid    = "IAMRead"
        Effect = "Allow"
        Action = [
          "iam:GetRole",
          "iam:GetRolePolicy",
          "iam:ListRolePolicies",
          "iam:ListAttachedRolePolicies",
          "iam:GetInstanceProfile",
          "iam:ListInstanceProfilesForRole",
          "iam:GetOpenIDConnectProvider",
        ]
        Resource = "*"
      },
      {
        Sid    = "IAMWorkloadRolePermissions"
        Effect = "Allow"
        Action = [
          "iam:CreateRole",
          "iam:AttachRolePolicy",
          "iam:DetachRolePolicy",
          "iam:PutRolePolicy",
          "iam:DeleteRolePolicy",
          "iam:PutRolePermissionsBoundary",
        ]
        Resource = "${local.iam_arn}:role/${var.workload_prefix}-*"
        Condition = {
          StringEquals = { "iam:PermissionsBoundary" = local.boundary_arn }
        }
      },
      {
        Sid    = "IAMWorkloadRoleLifecycle"
        Effect = "Allow"
        Action = [
          "iam:DeleteRole",
          "iam:TagRole",
          "iam:UntagRole",
          "iam:PassRole",
          "iam:UpdateAssumeRolePolicy",
        ]
        Resource = "${local.iam_arn}:role/${var.workload_prefix}-*"
      },
      {
        Sid    = "IAMInstanceProfiles"
        Effect = "Allow"
        Action = [
          "iam:CreateInstanceProfile",
          "iam:DeleteInstanceProfile",
          "iam:AddRoleToInstanceProfile",
          "iam:RemoveRoleFromInstanceProfile",
          "iam:TagInstanceProfile",
        ]
        Resource = "${local.iam_arn}:instance-profile/${var.workload_prefix}-*"
      },
      {
        Sid    = "IAMEKSOidcProvider"
        Effect = "Allow"
        Action = [
          "iam:CreateOpenIDConnectProvider",
          "iam:DeleteOpenIDConnectProvider",
          "iam:TagOpenIDConnectProvider",
        ]
        Resource = "${local.iam_arn}:oidc-provider/oidc.eks.${var.region}.amazonaws.com/*"
      },
      {
        Sid      = "IAMServiceLinkedRoles"
        Effect   = "Allow"
        Action   = ["iam:CreateServiceLinkedRole"]
        Resource = "${local.iam_arn}:role/aws-service-role/*"
      },
      {
        # El rol de CI comparte prefijo con los de workload: nunca puede modificarse a sí mismo.
        Sid      = "DenySelfModification"
        Effect   = "Deny"
        Action   = ["iam:*Role*"]
        Resource = aws_iam_role.gitlab_ci.arn
      },
      {
        Sid    = "EKSAdditionalInfrastructure"
        Effect = "Allow"
        Action = [
          "kms:*",
          "logs:*",
          "autoscaling:*"
        ]
        Resource = "*"
      },
      {
        Sid    = "SQS"
        Effect = "Allow"
        Action = [
          "sqs:*",
        ]
        Resource = "arn:aws:sqs:${var.region}:*:*"
      },
      {
        Sid    = "EventBridge"
        Effect = "Allow"
        Action = [
          "events:PutRule",
          "events:DeleteRule",
          "events:DescribeRule",
          "events:PutTargets",
          "events:RemoveTargets",
          "events:ListTargetsByRule",
          "events:ListTagsForResource",
          "events:TagResource",
        ]
        Resource = "arn:aws:events:${var.region}:*:rule/*"
      },
      {
        Sid    = "SSMParameters"
        Effect = "Allow"
        Action = [
          "ssm:GetParameter",
        ]
        Resource = "arn:aws:ssm:${var.region}::parameter/aws/service/*"
      },
      {
        Sid    = "ECRAuth"
        Effect = "Allow"
        Action = [
          "ecr:GetAuthorizationToken",
        ]
        Resource = "*"
      },
      {
        Sid    = "ECRReadWrite"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:PutImage",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:DescribeRepositories",
          "ecr:CreateRepository",
          "ecr:DeleteRepository",
          "ecr:ListImages",
          "ecr:DescribeImages",
          "ecr:TagResource",
        ]
        Resource = "arn:aws:ecr:${var.region}:*:repository/*"
      },
    ]
  })
}
