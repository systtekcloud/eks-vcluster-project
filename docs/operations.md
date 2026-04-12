# Operations Guide

## Troubleshooting

### Pods Stuck in Pending

```bash
# Check events
kubectl describe pod <pod-name> -n monitoring

# Common causes:
# 1. No Karpenter nodes available → check NodePool limits
kubectl get nodepool default -o jsonpath='{.status}'

# 2. PVC pending → check StorageClass
kubectl get pvc -n monitoring
kubectl get sc

# 3. Resource quota exceeded
kubectl describe resourcequota -n monitoring
```

### Prometheus Not Scraping Targets

```bash
# Check Prometheus targets
kubectl port-forward svc/monitoring-kube-prometheus-stack-prometheus 9090:9090 -n monitoring
# Open http://localhost:9090/targets

# Common causes:
# 1. ServiceMonitor not matching — check labels
kubectl get servicemonitor -n monitoring -o yaml

# 2. RBAC — Prometheus needs ClusterRole to discover targets
kubectl get clusterrole | grep prometheus

# 3. Network policy blocking scraping
kubectl get networkpolicy -n monitoring
```

### Grafana Dashboard Empty

```bash
# Check datasource
kubectl port-forward svc/monitoring-kube-prometheus-stack-grafana 3000:80 -n monitoring
# Go to Connections → Data sources → Prometheus → Test

# If datasource URL is wrong:
# Check values.yaml datasources section
# The Prometheus service name must match
kubectl get svc -n monitoring | grep prometheus
```

### Karpenter Nodes Not Launching

```bash
# Check Karpenter logs
kubectl logs -n kube-system -l app.kubernetes.io/name=karpenter -c controller --tail=100

# Common causes:
# 1. EC2NodeClass subnet selector not matching
kubectl get ec2nodeclass default -o yaml

# 2. IAM permissions — check Karpenter controller role
# 3. Instance type not available in AZ
```

## Alerting Configuration

### Connect Alertmanager to Slack

Add to `values.yaml`:

```yaml
kube-prometheus-stack:
  alertmanager:
    config:
      route:
        receiver: slack
        group_by: ['alertname', 'namespace']
        group_wait: 30s
        group_interval: 5m
        repeat_interval: 4h
      receivers:
        - name: slack
          slack_configs:
            - api_url: 'https://hooks.slack.com/services/YOUR/SLACK/WEBHOOK'
              channel: '#alerts'
              send_resolved: true
              title: '{{ .CommonAnnotations.summary }}'
              text: '{{ .CommonAnnotations.description }}'
```

### Connect to Email

```yaml
receivers:
  - name: email
    email_configs:
      - to: 'team@example.com'
        from: 'alertmanager@example.com'
        smarthost: 'smtp.example.com:587'
        auth_username: 'alertmanager@example.com'
        auth_password: 'password'
```

## Grafana Dashboard Backup

Dashboards are provisioned via Helm values (ConfigMaps). They persist across `helm upgrade`.

To export a custom dashboard:

```bash
# Export via API
curl -s http://localhost:3000/api/dashboards/uid/DASHBOARD_UID \
  -H "Authorization: Bearer $GRAFANA_API_KEY" \
  | jq '.dashboard' > dashboard-backup.json
```

To add a custom dashboard permanently, add it to `values.yaml` under `dashboards`.

## Upgrading the Stack

```bash
# 1. Update Chart.yaml dependency version
# 2. Rebuild dependencies
cd helm/charts/monitoring
helm dependency update

# 3. Dry-run first
helm upgrade monitoring . -n monitoring \
  -f values.yaml -f values-dev.yaml --dry-run

# 4. Apply
helm upgrade monitoring . -n monitoring \
  -f values.yaml -f values-dev.yaml

# 5. Rollback if needed
helm rollback monitoring -n monitoring
```

## OIDC Token Rotation

GitLab OIDC tokens are ephemeral (issued per job, valid for 1 hour). No manual rotation needed.

The AWS OIDC Identity Provider thumbprint may need updating if GitLab rotates their TLS certificate:

```bash
# Re-run Terraform to update thumbprint automatically
cd terraform
terraform apply -target=module.gitlab_oidc
```
