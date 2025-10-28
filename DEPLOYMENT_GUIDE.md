# FluxCD Multi-Environment Deployment Guide

## Overview

This guide covers deploying FluxCD across dev, staging, and production environments using a multi-repository approach.

## Prerequisites

- Kubernetes clusters (1.21+) for each environment
- FluxCD CLI installed (`brew install fluxcd/tap/flux` or see [official docs](https://fluxcd.io/docs/installation/))
- GitHub Personal Access Token with `repo` permissions
- kubectl configured with contexts for each cluster

## Environment Strategy

| Environment | Sync Strategy | Git Reference | Reconciliation Interval |
|-------------|---------------|---------------|------------------------|
| **Dev** | Automated | `main` branch | 1 minute |
| **Staging** | Manual (tags) | Git tags (e.g., `staging-v1.0.0`) | 5 minutes |
| **Production** | Manual (tags) | Git tags (e.g., `prod-v1.0.0`) | 10 minutes |

## Bootstrap Instructions

### 1. Set GitHub Token

```bash
export GITHUB_TOKEN=<your-personal-access-token>
```

### 2. Bootstrap Dev Environment

```bash
# Switch to dev cluster context
kubectl config use-context <dev-cluster-context>

# Verify cluster connection
kubectl cluster-info

# Bootstrap Flux
flux bootstrap github \
  --owner=misua \
  --repository=fluxcd-infrastructure \
  --branch=main \
  --path=clusters/dev \
  --personal \
  --token-auth

# Verify deployment
flux get all
kubectl get pods -n flux-system
kubectl get pods -n podinfo
```

### 3. Bootstrap Staging Environment

```bash
# Switch to staging cluster context
kubectl config use-context <staging-cluster-context>

# Bootstrap Flux
flux bootstrap github \
  --owner=misua \
  --repository=fluxcd-infrastructure \
  --branch=main \
  --path=clusters/staging \
  --personal \
  --token-auth
```

**Create staging-specific Flux resources:**

```bash
cd fluxcd-infrastructure

# Create clusters/staging/infrastructure.yaml
cat > clusters/staging/infrastructure.yaml <<EOF
---
apiVersion: kustomize.toolkit.fluxcd.io/v1
kind: Kustomization
metadata:
  name: infrastructure
  namespace: flux-system
spec:
  interval: 10m
  sourceRef:
    kind: GitRepository
    name: flux-system
    ref:
      tag: staging-v1.0.0  # Update this for each promotion
  path: ./infrastructure/overlays/staging
  prune: true
  wait: true
EOF

# Create clusters/staging/apps-repo.yaml
cat > clusters/staging/apps-repo.yaml <<EOF
---
apiVersion: source.toolkit.fluxcd.io/v1
kind: GitRepository
metadata:
  name: fluxcd-apps
  namespace: flux-system
spec:
  interval: 5m
  url: https://github.com/misua/fluxcd-apps
  ref:
    tag: staging-v1.0.0  # Update this for each promotion
  secretRef:
    name: flux-system
---
apiVersion: kustomize.toolkit.fluxcd.io/v1
kind: Kustomization
metadata:
  name: apps
  namespace: flux-system
spec:
  interval: 5m
  sourceRef:
    kind: GitRepository
    name: fluxcd-apps
  path: ./apps/overlays/staging
  prune: true
  wait: true
  dependsOn:
    - name: infrastructure
EOF

git add clusters/staging/
git commit -m "Add staging Flux resources"
git push origin main
```

### 4. Bootstrap Production Environment

```bash
# Switch to production cluster context
kubectl config use-context <production-cluster-context>

# Bootstrap Flux
flux bootstrap github \
  --owner=misua \
  --repository=fluxcd-infrastructure \
  --branch=main \
  --path=clusters/production \
  --personal \
  --token-auth
```

**Create production-specific Flux resources** (similar to staging, but with `prod-v1.0.0` tags).

## Promotion Workflow

### Promoting to Staging

1. **Test in dev** - Ensure changes work in dev environment
2. **Create staging tag:**
   ```bash
   git tag -a staging-v1.0.0 -m "Promote to staging: <description>"
   git push origin staging-v1.0.0
   ```
3. **Update staging GitRepository refs** in `clusters/staging/*.yaml` to point to the new tag
4. **Commit and push** the updated refs
5. **Verify deployment:**
   ```bash
   flux get all -n flux-system
   kubectl get pods -n podinfo
   ```

### Promoting to Production

1. **Test in staging** - Ensure changes work in staging
2. **Create production tag:**
   ```bash
   git tag -a prod-v1.0.0 -m "Promote to production: <description>"
   git push origin prod-v1.0.0
   ```
3. **Update production GitRepository refs** to point to the new tag
4. **Commit and push**
5. **Verify deployment**

## Monitoring and Troubleshooting

### Check Flux Status

```bash
# All resources
flux get all

# Specific resource types
flux get sources git
flux get kustomizations
flux get helmreleases

# Logs
flux logs --all-namespaces --follow
```

### Force Reconciliation

```bash
# Reconcile specific resource
flux reconcile source git flux-system
flux reconcile kustomization infrastructure
flux reconcile kustomization apps

# Reconcile with source update
flux reconcile kustomization flux-system --with-source
```

### Common Issues

**Issue: Kustomization not applying**
```bash
# Check kustomization status
flux get kustomizations
kubectl describe kustomization <name> -n flux-system

# Force reconcile
flux reconcile kustomization <name> --with-source
```

**Issue: GitRepository not updating**
```bash
# Check git source
flux get sources git
kubectl describe gitrepository <name> -n flux-system

# Force update
flux reconcile source git <name>
```

**Issue: Dependency not ready**
- Check that dependent resources are healthy
- Verify `dependsOn` references are correct
- Ensure infrastructure is deployed before apps

## Rollback Procedure

### Rollback via Git

```bash
# Revert to previous commit
git revert <commit-hash>
git push origin main

# Or reset to previous tag (staging/prod)
git tag -d staging-v1.0.1
git push origin :refs/tags/staging-v1.0.1
# Update GitRepository refs to previous tag
```

### Emergency Rollback

```bash
# Suspend Flux reconciliation
flux suspend kustomization apps
flux suspend kustomization infrastructure

# Manually apply previous manifests
kubectl apply -f <previous-manifests>

# Resume when ready
flux resume kustomization infrastructure
flux resume kustomization apps
```

## Uninstall Flux

```bash
flux uninstall --namespace=flux-system
```

## Security Best Practices

1. **Rotate GitHub PAT regularly** - Update the `flux-system` secret
2. **Use RBAC** - Limit Flux permissions per namespace
3. **Enable network policies** - Restrict Flux controller traffic
4. **Audit Git history** - All changes are tracked in Git
5. **Use signed commits** - Enable commit signing for production

## Related Documentation

- [Flux Documentation](https://fluxcd.io/docs/)
- [Kustomize Documentation](https://kustomize.io/)
- [Application Repository](https://github.com/misua/fluxcd-apps)
