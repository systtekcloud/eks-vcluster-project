# Architecture

## Network Architecture

```
┌───────────────────────────── VPC 10.0.0.0/16 ─────────────────────────────┐
│                                                                            │
│  ┌─── Public Subnets ───┐       ┌─── Private Subnets ───────────────────┐ │
│  │                       │       │                                       │ │
│  │  10.0.1.0/24  (AZ-a)  │       │  10.0.11.0/24  (AZ-a)                │ │
│  │  10.0.2.0/24  (AZ-b)  │       │  10.0.12.0/24  (AZ-b)                │ │
│  │  10.0.3.0/24  (AZ-c)  │       │  10.0.13.0/24  (AZ-c)                │ │
│  │                       │       │                                       │ │
│  │  ┌─────┐   ┌─────┐   │       │  ┌──────────┐   ┌──────────────────┐  │ │
│  │  │ IGW │   │ NAT │───│───────│─▶│ System   │   │ Karpenter Nodes  │  │ │
│  │  └──┬──┘   └─────┘   │       │  │ Nodes    │   │ (auto-scaled)    │  │ │
│  │     │                 │       │  └──────────┘   └──────────────────┘  │ │
│  └─────│─────────────────┘       └───────────────────────────────────────┘ │
│        │                                                                   │
│     Internet                                                               │
└────────────────────────────────────────────────────────────────────────────┘
```

**Decisions:**
- **Single NAT Gateway** for demo (cost saving ~$65/month × 2 AZs). Production should use multi-AZ NAT.
- **3 AZs** for high availability of the EKS control plane.
- Private subnets tagged with `karpenter.sh/discovery` for auto-detection.

## Compute Architecture

```
┌─────────────── EKS Cluster ────────────────────────────┐
│                                                         │
│  ┌── Managed Node Group (system) ──┐                    │
│  │  2× t3.medium                   │                    │
│  │  Taint: CriticalAddonsOnly      │                    │
│  │                                  │                    │
│  │  ┌───────────┐  ┌────────────┐  │                    │
│  │  │ CoreDNS   │  │ Karpenter  │  │                    │
│  │  │ kube-proxy│  │ Controller │  │                    │
│  │  │ vpc-cni   │  │            │  │                    │
│  │  └───────────┘  └─────┬──────┘  │                    │
│  └────────────────────────│─────────┘                    │
│                           │ provisions                   │
│                           ▼                              │
│  ┌── Karpenter Nodes (dynamic) ───────────────────────┐ │
│  │  m5/m6i/c5/c6i  (on-demand + spot)                 │ │
│  │  Consolidation: WhenEmptyOrUnderutilized           │ │
│  │  Max: 10 vCPUs                                     │ │
│  │                                                     │ │
│  │  ┌────────────┐  ┌─────────┐  ┌───────────────┐   │ │
│  │  │ Prometheus │  │ Grafana │  │ Sample App    │   │ │
│  │  │ Alertmgr   │  │         │  │ + Exporter    │   │ │
│  │  └────────────┘  └─────────┘  └───────────────┘   │ │
│  └─────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────┘
```

**Decisions:**
- **System nodes** are isolated via `CriticalAddonsOnly` taint — only kube-system and Karpenter run there.
- **Karpenter** manages all workload nodes dynamically. Consolidation policy reduces idle resources.
- **No Fargate** — simplifies operations (native DaemonSets, no CoreDNS patching).

## Monitoring Data Flow

```
Targets          Scraping               Storage             Visualization
────────         ────────               ───────             ─────────────
 Nodes    ─┐
 Pods     ─┤     ┌────────────┐    ┌─────────────┐    ┌──────────────┐
 Services ─┼────▶│ Prometheus │───▶│ PV (gp3)    │───▶│   Grafana    │
 Exporters─┤     │ (scrape    │    │ 50Gi        │    │ (dashboards) │
 kube-SM  ─┘     │  15s-30s)  │    └─────────────┘    └──────────────┘
                  └─────┬──────┘
                        │
                        ▼
                  ┌────────────┐
                  │ Alertmgr   │──▶ Slack / Email
                  └────────────┘
```

## CI/CD Flow

```
Developer        GitLab CI/CD          AWS
────────         ────────────          ───
 push    ──────▶ validate  ──────────▶ terraform fmt/validate
 MR             plan      ──────────▶ terraform plan
 merge   ──────▶ deploy-infra ───────▶ terraform apply (manual)
                deploy-monitoring ───▶ helm upgrade (manual)
                verify    ──────────▶ health + metrics checks

Authentication: GitLab OIDC Token → AWS STS AssumeRoleWithWebIdentity
```
