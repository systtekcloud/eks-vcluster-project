# Design: Vault + VSO on EKS via Terraform (prerequisite for ETDP-36)

> Status: **design / pending implementation**. No HCL yet.
> Vault is the platform's secret backbone (Vault + VSO), the same model used locally on
> kind. It must be deployed **before** any component that reads from it — starting with
> APISIX ([ETDP-36](https://systtekcloud.atlassian.net/browse/ETDP-36), see
> [apisix-eks.md](apisix-eks.md)). ETDP-30: *"Vault se instala externamente antes del stack GitOps."*

## Context

- **kind reference:** `cluster-kind-dev-to-pro/scripts/03-install-vault.sh` (Helm) +
  `04-seed-vault.sh` → `components/vault/setup/seed-secrets.sh`.
- **This repo (EKS):** the equivalent, Terraform-driven — "external" means *outside ArgoCD*,
  i.e. a `helm_release` in a Terraform module, same as `modules/addons` / `modules/karpenter`.
- **Chart versions (from kind):** `hashicorp/vault` `0.32.0`, `hashicorp/vault-secrets-operator`
  `1.3.0` — pin explicitly.
- **Unseal decision: AWS KMS auto-unseal** (see `cluster-kind-dev-to-pro/docs/vault/vault-autounseal.md`).
  Cloud-native; pods re-unseal themselves after Karpenter reschedules. `vault operator init`
  is still a one-time manual step.

## Module design — `terraform/modules/vault`

### AWS resources

- **KMS key** dedicated to Vault seal (`aws_kms_key` + alias `alias/eks-vcluster-vault-<env>`).
- **IRSA role** `eks-vcluster-vault-role` bound to SA `vault/vault` (OIDC provider from
  `module.eks`, same pattern as karpenter/lbc/ebs). Policy: `kms:Encrypt`, `kms:Decrypt`,
  `kms:DescribeKey` on that key only.

### Helm releases

- **`helm_release "vault"`** (repo `https://helm.releases.hashicorp.com`, chart `vault`,
  version pinned), namespace `vault`, HA + Raft (3 replicas), storage on **gp3** (default SC).
  The `seal "awskms"` block goes **inside `server.ha.raft.config`** (per the kind autounseal doc),
  and the KMS role ARN is annotated on `server.serviceAccount.annotations`:

  ```yaml
  server:
    ha:
      enabled: true
      replicas: 3
      raft:
        enabled: true
        setNodeId: true
        config: |
          ui = true
          listener "tcp" { tls_disable = 1; address = "[::]:8200"; cluster_address = "[::]:8201" }
          storage "raft" {
            path = "/vault/data"
            retry_join { leader_api_addr = "http://vault-0.vault-internal:8200" }
            retry_join { leader_api_addr = "http://vault-1.vault-internal:8200" }
            retry_join { leader_api_addr = "http://vault-2.vault-internal:8200" }
          }
          seal "awskms" {
            region     = "eu-west-1"
            kms_key_id = "<kms-key-arn-from-terraform>"
          }
          service_registration "kubernetes" {}
    dataStorage:
      enabled: true
      size: 5Gi
      storageClass: gp3
    serviceAccount:
      annotations:
        eks.amazonaws.com/role-arn: <vault-irsa-role-arn-from-terraform>
  ```

- **`helm_release "vault_secrets_operator"`** (chart `vault-secrets-operator`, pinned),
  namespace `vault-secrets-operator`. Wait for the VSO CRDs
  (`vaultauths`, `vaultstaticsecrets`, `vaultconnections`).

## Init & seeding (outside Terraform)

Terraform installs Vault + VSO but does **not** initialize or seed it (secrets must never land
in the state). One-time, as a runbook:

```bash
# 1. Init (recovery keys, since KMS auto-unseal is on)
kubectl exec -n vault vault-0 -- vault operator init -recovery-shares=5 -recovery-threshold=3
# Store recovery keys + root token securely. No manual unseal needed (KMS).

# 2. Verify
kubectl exec -n vault vault-0 -- vault status   # Initialized=true, Sealed=false, Seal Type=awskms

# 3. Seed — port the kind seed (components/vault/setup/seed-secrets.sh) to EKS:
#    KV paths incl. secret/platform/apisix/<env>, VSO roles (argocd-vso, demo-app-vso, ...),
#    matching the vault-seed runbook (ETDP-18/31).
```

## Wiring order (`02-core-infra`)

```
module.vpc
  └── module.eks
        ├── module.karpenter
        ├── module.argocd
        ├── module.addons
        ├── module.vault          (KMS + IRSA + vault + VSO)   ← NEW
        └── module.apisix         (depends_on = [module.vault, module.addons])  ← ETDP-36
```

After `terraform apply`: run the init + seed runbook, **then** APISIX can read
`secret/platform/apisix/<env>`.

## Open questions

1. **Seeding automation:** keep it a manual runbook (like kind), or wrap `seed-secrets.sh` in a
   small script under `scripts/`? (Secrets stay out of TF state either way.)
2. **Vault exposure:** ClusterIP + port-forward (like kind) for now, or an internal NLB via the
   AWS LBC? Start with ClusterIP.
3. **HA vs single replica for dev:** kind `dev` runs HA/Raft×3; for EKS dev we could drop to 1
   replica to save cost, keep ×3 for pre/pro (per-env tfvars).
4. Does a dedicated Jira ticket exist for "Deploy Vault to EKS", or should one be created as the
   parent of this work (prerequisite of ETDP-36)?

## References

- kind install: `cluster-kind-dev-to-pro/scripts/03-install-vault.sh`
- kind values: `cluster-kind-dev-to-pro/components/vault/values-vault.yaml`
- Auto-unseal blueprint: `cluster-kind-dev-to-pro/docs/vault/vault-autounseal.md`
- Seed: `cluster-kind-dev-to-pro/components/vault/setup/seed-secrets.sh`
- APISIX design (consumer): [apisix-eks.md](apisix-eks.md)
