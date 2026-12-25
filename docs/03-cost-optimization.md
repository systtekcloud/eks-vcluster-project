# Cost Optimization

Costs for the **infrastructure layer** (VPC, EKS, Karpenter, addons). Platform workloads (Vault, APISIX, monitoring) are deployed via gitops and add their own EBS/compute on top.

## Estimated Monthly Cost (dev host cluster)

| Resource | Config | Estimated |
|---|---|---|
| EKS control plane | 1 cluster | ~$73 |
| System nodes | 2× t3.medium (on-demand) | ~$60 |
| Karpenter nodes | mixed, Spot-first, `cpu` limit 10 | ~$40-90 |
| NAT Gateway | 1 (single AZ) | ~$32 + data |
| EBS volumes | gp3 (per workload) | ~$0.08/GB |
| S3 (TF state) | < 1 MB | ~$0 |
| SQS (interruption) | minimal | ~$0 |
| **Total (infra)** | | **~$210-260/month** |

> Estimates vary by region/workload. Use the [AWS Pricing Calculator](https://calculator.aws/) for precise numbers. Destroying the cluster (`scripts/pre-destroy.sh` + `terraform destroy`) drops this to ~$0; the `01-bootstrap` resources (S3, OIDC) stay at ~$0.

## Optimization Levers

### 1. NAT Gateway — biggest quick win

Single NAT (~$32/mo + $0.045/GB) is fine for dev. Options:

- ✅ **Single NAT** (current) — acceptable for dev/pre
- ❌ **Multi-AZ NAT** — 3× cost, only for production HA
- 🔄 **NAT instance** (t3.nano ~$4/mo) — cheaper but self-managed
- 💡 **VPC endpoints** (S3, ECR, STS) — cut NAT data-transfer for image pulls

### 2. Karpenter Spot-first

The NodePool allows Spot + on-demand. Prefer Spot for savings (60-90% on compute):

```yaml
requirements:
  - key: karpenter.sh/capacity-type
    operator: In
    values: ["spot"]   # drop "on-demand" for max savings
```

⚠️ Keep stateful/critical workloads (e.g. Vault, Prometheus storage) off pure Spot if data-loss on interruption is unacceptable.

### 3. Consolidation

Policy `WhenEmptyOrUnderutilized` (60s buffer): empty nodes removed after 60s, underutilized nodes replaced with right-sized instances, continuous bin-packing. No action needed.

### 4. Per-environment sizing

`karpenter_nodepool_cpu_limit` and `system_node_*` sizes live in
`terraform/02-core-infra/environments/{dev,pre,pro}.tfvars` — keep dev small, scale pre/pro deliberately.

### 5. gp3 default StorageClass

The default StorageClass is gp3 (encrypted), ~20% cheaper than gp2 at baseline with 3000 IOPS / 125 MB/s included. Applies to all PVCs unless overridden.

## Production Levers

- **Savings Plans / Reserved Instances** for the on-demand system baseline
- **Karpenter capacity-spread** topology for mixed on-demand/Spot
- **S3 Intelligent-Tiering** for the state bucket
- **VPC endpoints** to reduce NAT data-transfer cost
