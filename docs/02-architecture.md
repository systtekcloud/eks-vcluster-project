# Architecture — Platform Infra

This repo provisions the AWS infrastructure layer. Platform components (ArgoCD Applications, Vault, APISIX, etc.) live in the gitops repo ([gitops-base-platform](https://gitlab.com/eks-vcluster-platform/gitops-base-platform.git)).

## Design Decisions

| Decision | Choice | Reason |
|---|---|---|
| Infra boundary | VPC, EKS, Karpenter, IRSA, ArgoCD bootstrap | Terraform owns AWS resources + ArgoCD seed; everything else is gitops |
| GitOps engine | ArgoCD | Bootstrapped by Terraform; owns all platform components |
| Autoscaler | Karpenter v1 | Spot-first, node consolidation, EC2NodeClass per cluster |
| Multi-environment | vCluster (dev/pre/pro) | Isolated control planes, single host cluster cost |
| LBC deployment | Terraform addons module | Requires IRSA ARN from EKS OIDC — dynamic value, not portable as gitops |
| EBS CSI | EKS managed addon + IRSA | Required for PVCs; managed addon lifecycle |
| Default StorageClass | gp3 (encrypted) | Performance over gp2 at same cost |
| ArgoCD chart bootstrap | Local chart in infra repo | Bootstrap artifact belongs with the infra that deploys it |

## Layer Diagram

```
┌─────────────────────────────────────────────────────────────────┐
│  AWS Account (eu-west-1)                                         │
│                                                                  │
│  S3: eks-monitoring-cluster-tfstate  (Terraform state)          │
│  IAM: GitLab OIDC Provider + tfadmin Role          [01-bootstrap]│
│                                                                  │
│  ┌────────────────────────────────────────────────────────────┐ │
│  │  VPC 10.0.0.0/16                                           │ │
│  │  Public:  10.0.1-3.0/24  (NAT GW, NLB)                    │ │
│  │  Private: 10.0.11-13.0/24 (EKS nodes)                     │ │
│  │                                                            │ │
│  │  ┌──────────────────────────────────────────────────────┐ │ │
│  │  │  EKS Host Cluster (eks-vcluster-dev)   [02-core-infra]│ │ │
│  │  │                                                       │ │ │
│  │  │  System nodes (2x t3.medium, ON_DEMAND)               │ │ │
│  │  │  Karpenter nodes (Spot-first, auto-provisioned)       │ │ │
│  │  │                                                       │ │ │
│  │  │  kube-system: Karpenter · AWS LBC · CoreDNS · EBS CSI │ │ │
│  │  │  argo:        ArgoCD (App of Apps → gitops-base-platform)│ │
│  │  │  Platform namespaces: managed by ArgoCD from gitops   │ │ │
│  │  └──────────────────────────────────────────────────────┘ │ │
│  └────────────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────────┘
```

## Terraform Module Dependency Order

```
01-bootstrap  (one-time)
  S3 state bucket · GitLab OIDC · tfadmin role

02-core-infra
  module.vpc
    └── module.eks
          ├── module.karpenter
          ├── module.argocd      (depends_on: module.eks)
          └── module.addons      (depends_on: module.eks outputs)
```

Destroy order is the inverse — addons and argocd are destroyed before eks. Run `scripts/pre-destroy.sh` first to drain LoadBalancer Services and Karpenter NodeClaims before `terraform destroy`.

## IRSA Roles (managed by Terraform)

| Component | Service Account | Policy |
|---|---|---|
| AWS LBC | `kube-system/aws-lbc-aws-load-balancer-controller` | Custom (aws-lbc-policy.json) |
| EBS CSI | `kube-system/ebs-csi-controller-sa` | `AmazonEBSCSIDriverPolicy` |
| Karpenter | `kube-system/karpenter` | Custom (EC2, SQS, IAM Instance Profile) |

## Repos

| Repo | Responsibility |
|---|---|
| `eks-vcluster` (this) | Terraform infra: VPC, EKS, Karpenter, IRSA, ArgoCD bootstrap chart |
| `gitops-base-platform` | ArgoCD Applications: base/ (cluster-agnostic) + overlays/eks/ + overlays/kind/ |
