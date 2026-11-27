#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/karpenter-env.sh"

# Run on the dedicated lab cluster, not on clusters with other Karpenter workloads.
# Keep the controller running until it has finalized the lab's NodeClaims.
kubectl delete deployment/inflate -n default --ignore-not-found --timeout=5m

nodepools_crd=$(kubectl get crd nodepools.karpenter.sh --ignore-not-found -o name)
if [[ -n "$nodepools_crd" ]]; then
  kubectl delete nodepool/karpenter-general-purpose --ignore-not-found --timeout=10m
fi

nodeclaims_crd=$(kubectl get crd nodeclaims.karpenter.sh --ignore-not-found -o name)
if [[ -n "$nodeclaims_crd" ]]; then
  kubectl delete nodeclaims -l karpenter.sh/nodepool=karpenter-general-purpose \
    --ignore-not-found --wait --timeout=10m
fi

nodeclasses_crd=$(kubectl get crd ec2nodeclasses.karpenter.k8s.aws --ignore-not-found -o name)
if [[ -n "$nodeclasses_crd" ]]; then
  kubectl delete ec2nodeclass/karpenter-default --ignore-not-found --timeout=10m
fi

# Leave the CRD chart in place until the cluster is destroyed.
helm uninstall karpenter -n karpenter --ignore-not-found --wait --timeout 5m
echo "Lab workloads and controller removed. Review and run terraform destroy to remove the AWS infrastructure."
