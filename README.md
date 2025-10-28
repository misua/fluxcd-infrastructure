# FluxCD Infrastructure Repository

This repository contains infrastructure manifests for multi-environment GitOps deployment using FluxCD.

## Repository Structure

```
fluxcd-infrastructure/
├── clusters/           # Per-environment Flux bootstrap configurations
│   ├── dev/           # Development cluster configs
│   ├── staging/       # Staging cluster configs
│   └── production/    # Production cluster configs
└── infrastructure/    # Infrastructure manifests
    ├── base/          # Base infrastructure resources
    └── overlays/      # Environment-specific overlays
        ├── dev/
        ├── staging/
        └── production/
```

## Environments

- **dev**: Automated sync from `main` branch (1-minute interval)
- **staging**: Manual promotion via Git tags (e.g., `staging-v1.0.0`)
- **production**: Manual promotion via Git tags (e.g., `prod-v1.0.0`)

## Infrastructure Components

This repository manages:
- Kubernetes operators (cert-manager, ingress-nginx, etc.)
- Custom Resource Definitions (CRDs)
- Cluster-wide RBAC policies
- Network policies
- Monitoring and logging infrastructure
- Resource quotas and limits

## Bootstrap Instructions

### Prerequisites
- Kubernetes cluster (1.21+)
- FluxCD CLI installed
- GitHub PAT with `repo` permissions set as `GITHUB_TOKEN`
- kubectl configured for target cluster

### Bootstrap Dev Environment
```bash
export GITHUB_TOKEN=<your-pat>
kubectl config use-context <dev-cluster>

flux bootstrap github \
  --owner=misua \
  --repository=fluxcd-infrastructure \
  --branch=main \
  --path=clusters/dev \
  --personal \
  --token-auth
```

### Bootstrap Staging Environment
```bash
kubectl config use-context <staging-cluster>

flux bootstrap github \
  --owner=misua \
  --repository=fluxcd-infrastructure \
  --branch=main \
  --path=clusters/staging \
  --personal \
  --token-auth
```

### Bootstrap Production Environment
```bash
kubectl config use-context <production-cluster>

flux bootstrap github \
  --owner=misua \
  --repository=fluxcd-infrastructure \
  --branch=main \
  --path=clusters/production \
  --personal \
  --token-auth
```

## Promotion Workflow

### Staging Promotion
```bash
git tag -a staging-v1.0.0 -m "Promote to staging"
git push origin staging-v1.0.0
```

### Production Promotion
```bash
git tag -a prod-v1.0.0 -m "Promote to production"
git push origin prod-v1.0.0
```

## Monitoring

Check Flux status:
```bash
flux get all
flux logs
```

## Related Repositories

- [fluxcd-apps](https://github.com/misua/fluxcd-apps) - Application manifests
