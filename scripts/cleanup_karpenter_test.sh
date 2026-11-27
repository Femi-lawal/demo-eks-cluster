#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/karpenter-env.sh"

kubectl scale deployment/inflate --replicas=0 -n default
echo "Empty nodes become eligible for consolidation after 30 seconds. Termination can take longer."
kubectl get nodeclaims -l karpenter.sh/nodepool=karpenter-general-purpose
