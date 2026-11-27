#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/karpenter-env.sh"

kubectl scale deployment/inflate --replicas=5 -n default
kubectl rollout status deployment/inflate -n default --timeout=10m
kubectl get pods -n default -l app=inflate -o wide
kubectl get nodeclaims -l karpenter.sh/nodepool=karpenter-general-purpose
