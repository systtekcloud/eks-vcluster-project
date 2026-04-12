# Cost Optimization

## Estimated Monthly Costs (Demo Config)

| Resource | Config | Estimated Cost |
|---|---|---|
| EKS Control Plane | 1 cluster | ~$73 |
| System Nodes | 2× t3.medium (on-demand) | ~$60 |
| Karpenter Nodes | ~2× m5.large (mixed) | ~$70-100 |
| NAT Gateway | 1 (single AZ) | ~$32 + data transfer |
| S3 (TF state) | < 1 MB | ~$0 |
| SQS (interruption) | Minimal messages | ~$0 |
| EBS Volumes | ~120 Gi gp3 total | ~$10 |
| **Total (estimate)** | | **~$245-275/month** |

> **Note:** Costs vary by region and workload. Use [AWS Pricing Calculator](https://calculator.aws/) for precise estimates.

## Optimization Strategies

### 1. NAT Gateway — Biggest Quick Win

**Current:** Single NAT Gateway (~$32/month + $0.045/GB data).

**Options:**
- ✅ **Single NAT** (current) — acceptable for demo/dev
- ❌ **Multi-AZ NAT** — 3× $32 = $96/month. Only for production HA
- 🔄 **NAT Instance** — t3.nano ~$4/month, but you manage it

### 2. Karpenter Spot Instances

The NodePool already supports Spot. To prefer Spot:

```yaml
# In karpenter-nodepool.yaml
requirements:
  - key: karpenter.sh/capacity-type
    operator: In
    values: ["spot"]  # Remove "on-demand" for max savings
```

**Savings:** 60-90% on compute for non-critical workloads.

**⚠️ Warning:** Don't use Spot for Prometheus storage nodes if retention data loss is unacceptable.

### 3. Consolidation Policy

Current policy: `WhenEmptyOrUnderutilized` with 60s buffer.

This means:
- Empty nodes are removed after 60 seconds
- Underutilized nodes are replaced with right-sized instances
- Karpenter continuously optimizes bin-packing

### 4. EBS gp3 vs gp2

**Current:** gp3 (used for Prometheus PVs).

gp3 advantages:
- 20% cheaper than gp2 at baseline ($0.08/GB vs $0.10/GB)
- 3000 IOPS + 125 MB/s included (gp2 scales with size)
- Better for Prometheus write-heavy workloads

### 5. Right-Size Resources

Review actual usage after running for a few days:

```bash
# Check actual resource usage
kubectl top pods -n monitoring
kubectl top nodes

# Compare with requests/limits in values.yaml
```

Adjust `values-dev.yaml` resource requests/limits based on observed usage.

### 6. Schedule Non-Essential Workloads

For dev environments, consider scaling down during off-hours:

```bash
# Scale down at night (CronJob or external scheduler)
kubectl scale deployment monitoring-kube-prometheus-stack-grafana --replicas=0 -n monitoring
```

## Production Cost Optimizations

For production, consider:
- **Savings Plans** or **Reserved Instances** for system nodes (guaranteed baseline)
- **Karpenter capacity-spread** topology for mixed on-demand/spot
- **S3 Intelligent Tiering** for Terraform state bucket
- **VPC Endpoints** to reduce NAT data transfer costs
