#!/bin/bash
set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo "🔍 FluxCD Health Check"
echo "======================"
echo ""

# Check if flux CLI is installed
if ! command -v flux &> /dev/null; then
    echo -e "${RED}❌ Flux CLI not found. Please install it first.${NC}"
    echo "   Install: brew install fluxcd/tap/flux"
    exit 1
fi

echo -e "${GREEN}✅ Flux CLI installed${NC}"
flux --version
echo ""

# Check cluster connectivity
echo "🔗 Checking cluster connectivity..."
if ! kubectl cluster-info &> /dev/null; then
    echo -e "${RED}❌ Cannot connect to Kubernetes cluster${NC}"
    exit 1
fi
echo -e "${GREEN}✅ Connected to cluster${NC}"
kubectl cluster-info | head -n 1
echo ""

# Check Flux installation
echo "🔍 Checking Flux installation..."
if ! kubectl get namespace flux-system &> /dev/null; then
    echo -e "${RED}❌ Flux is not installed (flux-system namespace not found)${NC}"
    exit 1
fi
echo -e "${GREEN}✅ Flux namespace exists${NC}"
echo ""

# Check Flux controllers
echo "🎛️  Checking Flux controllers..."
CONTROLLERS=("source-controller" "kustomize-controller" "helm-controller" "notification-controller")
ALL_HEALTHY=true

for controller in "${CONTROLLERS[@]}"; do
    if kubectl get deployment "$controller" -n flux-system &> /dev/null; then
        READY=$(kubectl get deployment "$controller" -n flux-system -o jsonpath='{.status.readyReplicas}')
        DESIRED=$(kubectl get deployment "$controller" -n flux-system -o jsonpath='{.status.replicas}')
        
        if [ "$READY" == "$DESIRED" ] && [ "$READY" != "" ]; then
            echo -e "${GREEN}✅ $controller: $READY/$DESIRED ready${NC}"
        else
            echo -e "${RED}❌ $controller: $READY/$DESIRED ready${NC}"
            ALL_HEALTHY=false
        fi
    else
        echo -e "${RED}❌ $controller: not found${NC}"
        ALL_HEALTHY=false
    fi
done
echo ""

# Check GitRepositories
echo "📦 Checking GitRepositories..."
GIT_REPOS=$(kubectl get gitrepository -n flux-system -o jsonpath='{.items[*].metadata.name}')

if [ -z "$GIT_REPOS" ]; then
    echo -e "${YELLOW}⚠️  No GitRepositories found${NC}"
else
    for repo in $GIT_REPOS; do
        READY=$(kubectl get gitrepository "$repo" -n flux-system -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')
        if [ "$READY" == "True" ]; then
            REVISION=$(kubectl get gitrepository "$repo" -n flux-system -o jsonpath='{.status.artifact.revision}')
            echo -e "${GREEN}✅ $repo: $REVISION${NC}"
        else
            MESSAGE=$(kubectl get gitrepository "$repo" -n flux-system -o jsonpath='{.status.conditions[?(@.type=="Ready")].message}')
            echo -e "${RED}❌ $repo: $MESSAGE${NC}"
            ALL_HEALTHY=false
        fi
    done
fi
echo ""

# Check Kustomizations
echo "🔧 Checking Kustomizations..."
KUSTOMIZATIONS=$(kubectl get kustomization -n flux-system -o jsonpath='{.items[*].metadata.name}')

if [ -z "$KUSTOMIZATIONS" ]; then
    echo -e "${YELLOW}⚠️  No Kustomizations found${NC}"
else
    for kust in $KUSTOMIZATIONS; do
        READY=$(kubectl get kustomization "$kust" -n flux-system -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')
        if [ "$READY" == "True" ]; then
            REVISION=$(kubectl get kustomization "$kust" -n flux-system -o jsonpath='{.status.lastAppliedRevision}')
            echo -e "${GREEN}✅ $kust: $REVISION${NC}"
        else
            MESSAGE=$(kubectl get kustomization "$kust" -n flux-system -o jsonpath='{.status.conditions[?(@.type=="Ready")].message}')
            echo -e "${RED}❌ $kust: $MESSAGE${NC}"
            ALL_HEALTHY=false
        fi
    done
fi
echo ""

# Check managed namespaces
echo "📁 Checking managed namespaces..."
NAMESPACES=("monitoring" "ingress-nginx" "podinfo")

for ns in "${NAMESPACES[@]}"; do
    if kubectl get namespace "$ns" &> /dev/null; then
        echo -e "${GREEN}✅ $ns${NC}"
    else
        echo -e "${YELLOW}⚠️  $ns: not found${NC}"
    fi
done
echo ""

# Check sample application
echo "🚀 Checking sample application (podinfo)..."
if kubectl get namespace podinfo &> /dev/null; then
    PODS=$(kubectl get pods -n podinfo -o jsonpath='{.items[*].metadata.name}')
    if [ -z "$PODS" ]; then
        echo -e "${YELLOW}⚠️  No pods found in podinfo namespace${NC}"
    else
        for pod in $PODS; do
            STATUS=$(kubectl get pod "$pod" -n podinfo -o jsonpath='{.status.phase}')
            if [ "$STATUS" == "Running" ]; then
                echo -e "${GREEN}✅ $pod: $STATUS${NC}"
            else
                echo -e "${RED}❌ $pod: $STATUS${NC}"
                ALL_HEALTHY=false
            fi
        done
    fi
else
    echo -e "${YELLOW}⚠️  podinfo namespace not found${NC}"
fi
echo ""

# Summary
echo "📊 Summary"
echo "=========="
if [ "$ALL_HEALTHY" = true ]; then
    echo -e "${GREEN}✅ All Flux components are healthy!${NC}"
    exit 0
else
    echo -e "${RED}❌ Some components are not healthy. Check the output above.${NC}"
    echo ""
    echo "💡 Troubleshooting tips:"
    echo "   - Run: flux logs --all-namespaces --follow"
    echo "   - Run: kubectl get events -n flux-system --sort-by='.lastTimestamp'"
    echo "   - Check: TROUBLESHOOTING.md"
    exit 1
fi
