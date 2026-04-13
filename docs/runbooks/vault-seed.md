# Runbook: Vault Secret Seeding

After cluster bootstrap, Vault starts in dev mode with an empty secret store. Before platform components in wave 2 can start, the required secrets must exist in Vault.

## When to run this

After `terraform apply` completes and Vault pod is Running, before ArgoCD wave 2 components sync (VSO, Keycloak, APISIX).

## Verify Vault is ready

```bash
kubectl wait --for=condition=Ready pod/vault-0 -n vault --timeout=120s
kubectl exec -it vault-0 -n vault -- vault status
# Expected: Sealed: false, HA Enabled: false (dev mode)
```

## Required platform secrets

### Keycloak secrets

Used by CloudNativePG (DB credentials) and Keycloak (admin password).
VSO syncs these into K8s Secrets `keycloak-db-secret` and `keycloak-admin-secret`.

```bash
kubectl exec -it vault-0 -n vault -- \
  vault kv put secret/platform/keycloak \
    db_password=<choose-a-password> \
    admin-password=<choose-a-password>
```

### Verify secrets were written

```bash
kubectl exec -it vault-0 -n vault -- vault kv list secret/platform/
# Expected: keycloak

kubectl exec -it vault-0 -n vault -- vault kv get secret/platform/keycloak
# Expected: db_password = keycloak-pass
```

## App secrets (per app, before deploying)

When deploying an app that uses Vault secrets via VSO, seed its secrets before deploying the umbrella chart.

Pattern:

```bash
kubectl exec -it vault-0 -n vault -- \
  vault kv put secret/apps/<app-name>/<secret-name> \
    key=value \
    key2=value2
```

Example for an app called `my-api` that needs a third-party API key:

```bash
kubectl exec -it vault-0 -n vault -- \
  vault kv put secret/apps/my-api/external-api \
    api_key=abc123 \
    api_secret=xyz789
```

The app's umbrella chart `values.yaml` would reference this as:

```yaml
vault:
  enabled: true
  secrets:
    - name: external-api
      path: apps/my-api/external-api
      destination: my-api-external-secret
```

VSO then creates a K8s Secret `my-api-external-secret` in the app namespace with the keys from Vault.

## Vault UI (optional)

```bash
kubectl port-forward svc/vault -n vault 8200:8200 &
open http://localhost:8200
# Token: root  (dev mode token)
```

## Notes

- Vault runs in **dev mode** — data is in-memory and lost on pod restart. Re-seed after any Vault restart.
- Dev mode root token is `root` — do not use in real production environments.
- In a production setup, replace dev mode with HA Vault + auto-unseal via AWS KMS.
