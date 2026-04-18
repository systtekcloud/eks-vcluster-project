# EKS Platform

A production-grade Kubernetes platform template on AWS EKS. Designed as a learning ground for Platform Engineering with GitOps — deploy a full platform stack in minutes, destroy it when done.

## What This Builds

One `terraform apply` + ArgoCD sync gives you:

- **EKS cluster** with Karpenter autoscaling (spot-first, scale to zero when idle)
- **GitOps** via ArgoCD with App of Apps pattern
- **Multi-environment** isolation via vCluster (dev / pre / pro) on a single cluster
- **Secrets management** — HashiCorp Vault + Vault Secrets Operator (apps see native K8s Secrets)
- **Ingress** — APISIX API Gateway backed by AWS Load Balancer Controller
- **Observability** — Prometheus Stack + Grafana (SSO via Keycloak)
- **Databases** — CloudNativePG (PostgreSQL) and MongoDB Community operators
- **Cloud resources** — Crossplane AWS providers (RDS, S3 on demand)
- **Backup** — Velero → S3
- **Promotion pipeline** — Kargo (dev → pre → pro)
- **Policy enforcement** — Kyverno (namespace isolation, pod security)
- **Auth** — Keycloak (Grafana SSO today, APISIX JWT validation next)

Apps deploy via an **umbrella Helm chart** that bundles the app with its full platform needs (DB, secrets, monitoring rules, dashboards, ingress, backup) as opt-in feature flags.

## Architecture

```
AWS Account
└── VPC (3 AZs)
    └── EKS Host Cluster
        ├── kube-system:  Karpenter, AWS LBC
        ├── argocd:       ArgoCD + Kargo
        ├── platform:     Vault, Prometheus, Grafana, Keycloak,
        │                 APISIX, Velero, Crossplane,
        │                 CloudNativePG op, MongoDB op, Kyverno
        ├── vcluster-dev  → apps in dev
        ├── vcluster-pre  → apps in pre
        └── vcluster-pro  → apps in pro
```

See [docs/architecture.md](docs/architecture.md) for the full design.

## Stack

| Layer | Technology |
|---|---|
| Infra | Terraform ≥ 1.10, AWS provider ~> 5.0 |
| Cluster | EKS 1.35, Karpenter 1.1.x |
| GitOps | ArgoCD 2.x, Kargo 1.x |
| Multi-env | vCluster 0.20.x |
| Ingress | APISIX + AWS Load Balancer Controller |
| Secrets | HashiCorp Vault OSS + Vault Secrets Operator |
| Auth | Keycloak |
| Observability | kube-prometheus-stack, Grafana |
| Databases | CloudNativePG, MongoDB Community Operator |
| Cloud resources | Crossplane (provider-aws-s3, provider-aws-rds) |
| Backup | Velero + velero-plugin-for-aws |
| Policy | Kyverno |
| CI/CD | GitLab CI with OIDC federation (no static credentials) |

## Prerequisites

```bash
# Required tools
terraform >= 1.10
aws-cli v2
kubectl
helm >= 3.14
argocd-cli       # optional, for CLI operations
```

AWS credentials with `devops` profile configured. The `terraform.tfvars` must be populated — see [docs/getting-started.md](docs/getting-started.md).

## Quick Start

```bash
# 1. Bootstrap — S3 state bucket + GitLab OIDC
cd terraform/01-bootstrap
terraform init && terraform apply

# 2. Core infra — VPC, EKS, Karpenter, ArgoCD
cd ../02-core-infra
terraform init
terraform apply -var-file="environments/dev.tfvars"

# 3. Configure kubeconfig
aws eks update-kubeconfig --region eu-west-1 --name eks-monitoring-cluster-dev

# 4. Seed Vault secrets (required before platform components start)
# See docs/runbooks/vault-seed.md

# 5. Watch ArgoCD sync the platform
kubectl port-forward svc/argocd-server -n argocd 8080:443
# Open http://localhost:8080
```

Full step-by-step in [docs/getting-started.md](docs/getting-started.md).

## Deploying an App

Apps use the umbrella chart at `charts/app-umbrella/`:

```bash
helm install my-app charts/app-umbrella/ \
  --set app.image.repository=my-registry/my-app \
  --set namespace=my-app \
  --set postgresql.enabled=true \
  --set monitoring.enabled=true \
  --set ingress.enabled=true \
  --set ingress.host=my-app.example.com
```

See [docs/runbooks/deploy-app.md](docs/runbooks/deploy-app.md).

## Teardown

Terraform doesn't own resources created dynamically by in-cluster controllers
(NLBs from Services, EC2 from Karpenter). Run the pre-destroy cleanup first or
you'll hit IGW `DependencyViolation` and orphan EC2 instances that keep billing.

```bash
./scripts/pre-destroy.sh                       # drains LBs + Karpenter nodes
cd terraform/02-core-infra
terraform destroy -var-file="environments/dev.tfvars"
# Cost drops to ~$0. S3 state bucket and GitLab OIDC role survive (01-bootstrap).
```

## Repository Structure

```
├── terraform/
│   ├── 01-bootstrap/        # S3 state, GitLab OIDC
│   ├── 02-core-infra/       # VPC, EKS, Karpenter, ArgoCD
│   └── modules/             # vpc, eks, karpenter, gitlab-oidc
├── gitops/
│   ├── platform/            # ArgoCD App of Apps + platform components
│   └── apps/                # ArgoCD Applications for business apps
├── charts/
│   └── app-umbrella/        # Umbrella chart template for apps
└── docs/
    ├── architecture.md      # Design decisions and diagrams
    ├── getting-started.md   # Full bootstrap guide
    ├── components/          # Per-component deep dives
    └── runbooks/            # Operational procedures
```

## Documentation

| Doc | Description |
|---|---|
| [Architecture](docs/architecture.md) | Design decisions, component interactions, trade-offs |
| [Getting Started](docs/getting-started.md) | Full bootstrap from zero |
| [Karpenter](docs/components/karpenter.md) | Autoscaling operations and configuration |
| [GitLab OIDC](docs/components/gitlab-oidc.md) | AWS OIDC federation for CI/CD |
| [Vault Seed](docs/runbooks/vault-seed.md) | Seed secrets after cluster bootstrap |
| [Deploy App](docs/runbooks/deploy-app.md) | Deploy an app with the umbrella chart |
| [Promote App](docs/runbooks/promote-app.md) | Promote across dev → pre → pro via Kargo |
