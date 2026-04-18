# -----------------------------------------------------------------------------
# AWS Load Balancer Controller
# Installed via Helm — values wired dynamically from Terraform outputs
# -----------------------------------------------------------------------------
resource "helm_release" "aws_lbc" {
  name       = "aws-lbc"
  namespace  = "kube-system"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  version    = var.aws_lbc_chart_version
  wait       = true
  timeout    = 600

  set = [
    {
      name  = "clusterName"
      value = var.cluster_name
    },
    {
      name  = "region"
      value = var.region
    },
    {
      name  = "vpcId"
      value = var.vpc_id
    },
    {
      name  = "serviceAccount.create"
      value = "true"
    },
    {
      name  = "serviceAccount.name"
      value = "aws-lbc-aws-load-balancer-controller"
    },
    {
      name  = "serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn"
      value = var.aws_lbc_role_arn
    },
  ]
}

# -----------------------------------------------------------------------------
# Default StorageClass — gp3
# EBS CSI driver is installed as an EKS managed addon in the eks module
# -----------------------------------------------------------------------------
resource "kubernetes_storage_class_v1" "gp3" {
  metadata {
    name = "gp3"
    annotations = {
      "storageclass.kubernetes.io/is-default-class" = "true"
    }
  }

  storage_provisioner    = "ebs.csi.aws.com"
  reclaim_policy         = "Delete"
  volume_binding_mode    = "WaitForFirstConsumer"
  allow_volume_expansion = true

  parameters = {
    type      = "gp3"
    encrypted = "true"
    fsType    = "ext4"
  }

  depends_on = [var.ebs_csi_addon_ready]
}
