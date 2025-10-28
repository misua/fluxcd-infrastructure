# FluxCD Troubleshooting Guide

## Quick Diagnostics

### Check Overall Health

```bash
# Check all Flux resources
flux get all

# Check Flux controller pods
kubectl get pods -n flux-system

# Check Flux logs
flux logs --all-namespaces --follow --level=error
```

### Verify Prerequisites

```bash
# Check Flux version
flux --version

# Check cluster compatibility
flux check --pre

# Verify GitHub token
echo $GITHUB_TOKEN | wc -c  # Should be > 40 characters
```

## Common Issues

### 1. GitRepository Not Reconciling

**Symptoms:**
- GitRepository shows "False" in READY column
- Error: "authentication required" or "repository not found"

**Solutions:**

```bash
# Check GitRepository status
flux get sources git
kubectl describe gitrepository flux-system -n flux-system

# Verify secret exists and is valid
kubectl get secret flux-system -n flux-system
kubectl get secret flux-system -n flux-system -o jsonpath='{.data.password}' | base64 -d | wc -c

# Recreate secret if needed
kubectl delete secret flux-system -n flux-system
flux create secret git flux-system \
  --url=https://github.com/misua/fluxcd-infrastructure \
  --username=misua \
  --password=$GITHUB_TOKEN \
  --namespace=flux-system

# Force reconciliation
flux reconcile source git flux-system
```

### 2. Kustomization Build Failures

**Symptoms:**
- Kustomization shows "False" in READY column
- Error: "kustomize build failed"

**Solutions:**

```bash
# Check kustomization status
flux get kustomizations
kubectl describe kustomization infrastructure -n flux-system

# Test kustomize build locally
cd fluxcd-infrastructure
kustomize build infrastructure/overlays/dev

# Common fixes:
# - Remove namespace field from kustomization.yaml if transforming namespace resources
# - Ensure all referenced files exist
# - Check for YAML syntax errors
# - Verify patch targets exist in base
```

### 3. Dependency Not Ready

**Symptoms:**
- Kustomization waiting with message: "dependency 'flux-system/infrastructure' is not ready"

**Solutions:**

```bash
# Check dependency status
flux get kustomizations

# Reconcile dependencies in order
flux reconcile kustomization infrastructure --with-source
sleep 5
flux reconcile kustomization apps

# Verify dependsOn references
kubectl get kustomization apps -n flux-system -o yaml | grep -A 5 dependsOn
```

### 4. Image Pull Errors

**Symptoms:**
- Pods stuck in "ImagePullBackOff" or "ErrImagePull"

**Solutions:**

```bash
# Check pod status
kubectl get pods -n podinfo
kubectl describe pod <pod-name> -n podinfo

# Verify image exists
docker pull ghcr.io/stefanprodan/podinfo:6.5.4

# Check image pull secrets if using private registry
kubectl get secrets -n podinfo
```

### 5. Resource Quota Exceeded

**Symptoms:**
- Pods stuck in "Pending" state
- Error: "exceeded quota"

**Solutions:**

```bash
# Check resource quotas
kubectl get resourcequota -n monitoring
kubectl describe resourcequota monitoring-quota -n monitoring

# Check current resource usage
kubectl top pods -n monitoring

# Adjust quotas in infrastructure/overlays/<env>/resource-quotas-patch.yaml
```

### 6. Flux Controllers Not Starting

**Symptoms:**
- Flux controller pods in CrashLoopBackOff or Error state

**Solutions:**

```bash
# Check controller status
kubectl get pods -n flux-system

# Check controller logs
kubectl logs -n flux-system deployment/source-controller
kubectl logs -n flux-system deployment/kustomize-controller
kubectl logs -n flux-system deployment/helm-controller
kubectl logs -n flux-system deployment/notification-controller

# Reinstall Flux if needed
flux uninstall --namespace=flux-system
flux bootstrap github --owner=misua --repository=fluxcd-infrastructure --branch=main --path=clusters/dev --personal --token-auth
```

### 7. Slow Reconciliation

**Symptoms:**
- Changes take too long to apply
- Reconciliation interval seems ignored

**Solutions:**

```bash
# Check reconciliation intervals
flux get sources git
flux get kustomizations

# Force immediate reconciliation
flux reconcile source git flux-system
flux reconcile kustomization infrastructure --with-source

# Adjust intervals in resource specs
# For dev: interval: 1m
# For staging: interval: 5m
# For production: interval: 10m
```

### 8. Namespace Already Exists Conflicts

**Symptoms:**
- Error: "namespaces 'monitoring' already exists"

**Solutions:**

```bash
# Option 1: Let Flux manage the namespace
kubectl delete namespace monitoring
flux reconcile kustomization infrastructure

# Option 2: Add label to existing namespace
kubectl label namespace monitoring toolkit.fluxcd.io/tenant=platform

# Option 3: Use server-side apply
# Add to Kustomization spec:
spec:
  force: true
  prune: true
```

## Debugging Commands

### Inspect Flux Resources

```bash
# Get all Flux custom resources
kubectl get gitrepositories -A
kubectl get kustomizations -A
kubectl get helmreleases -A
kubectl get helmrepositories -A

# Detailed resource info
kubectl describe gitrepository flux-system -n flux-system
kubectl describe kustomization infrastructure -n flux-system

# View resource YAML
kubectl get kustomization apps -n flux-system -o yaml
```

### Check Events

```bash
# Flux system events
kubectl get events -n flux-system --sort-by='.lastTimestamp'

# Application namespace events
kubectl get events -n podinfo --sort-by='.lastTimestamp'

# Watch events in real-time
kubectl get events -n flux-system --watch
```

### Validate Manifests

```bash
# Dry-run kustomize build
kustomize build infrastructure/overlays/dev --dry-run

# Validate YAML syntax
yamllint infrastructure/

# Check for duplicate resources
kustomize build infrastructure/overlays/dev | grep -E "^kind:|^  name:"
```

## Performance Tuning

### Reduce Reconciliation Load

```bash
# Increase intervals for stable environments
# In GitRepository spec:
spec:
  interval: 10m  # Instead of 1m

# In Kustomization spec:
spec:
  interval: 10m
  retryInterval: 2m
```

### Optimize Git Operations

```bash
# Use shallow clones (Flux does this by default)
# Verify in GitRepository status:
kubectl get gitrepository flux-system -n flux-system -o yaml | grep -A 5 artifact
```

## Emergency Procedures

### Suspend All Reconciliation

```bash
# Suspend all kustomizations
flux suspend kustomization --all

# Suspend specific kustomization
flux suspend kustomization apps

# Resume when ready
flux resume kustomization apps
flux resume kustomization --all
```

### Complete Reset

```bash
# 1. Suspend Flux
flux suspend kustomization --all

# 2. Delete all Flux-managed resources
kubectl delete kustomization --all -n flux-system
kubectl delete gitrepository --all -n flux-system

# 3. Uninstall Flux
flux uninstall --namespace=flux-system

# 4. Clean up namespaces (if needed)
kubectl delete namespace monitoring ingress-nginx podinfo

# 5. Re-bootstrap
flux bootstrap github --owner=misua --repository=fluxcd-infrastructure --branch=main --path=clusters/dev --personal --token-auth
```

## Getting Help

### Collect Diagnostic Information

```bash
# Create diagnostic bundle
mkdir flux-diagnostics
cd flux-diagnostics

# Collect Flux resources
flux get all > flux-resources.txt
kubectl get all -n flux-system > flux-system-resources.txt

# Collect logs
kubectl logs -n flux-system deployment/source-controller > source-controller.log
kubectl logs -n flux-system deployment/kustomize-controller > kustomize-controller.log
kubectl logs -n flux-system deployment/helm-controller > helm-controller.log
kubectl logs -n flux-system deployment/notification-controller > notification-controller.log

# Collect events
kubectl get events -n flux-system > flux-system-events.txt

# Collect resource definitions
kubectl get gitrepository flux-system -n flux-system -o yaml > gitrepository-flux-system.yaml
kubectl get kustomization infrastructure -n flux-system -o yaml > kustomization-infrastructure.yaml
kubectl get kustomization apps -n flux-system -o yaml > kustomization-apps.yaml

# Create tarball
cd ..
tar -czf flux-diagnostics.tar.gz flux-diagnostics/
```

### Useful Resources

- [Flux Documentation](https://fluxcd.io/docs/)
- [Flux GitHub Discussions](https://github.com/fluxcd/flux2/discussions)
- [Flux Slack Channel](https://cloud-native.slack.com/messages/flux)
- [Kustomize Troubleshooting](https://kubectl.docs.kubernetes.io/faq/kustomize/)
