#!/usr/bin/env bash
set -euo pipefail
usage() {
  echo "Usage: bash scripts/balanced-lab.sh {setup|seed POLICY|drop-burst|status|collect LABEL|reset|cleanup}" >&2
  exit 2
}

action=${1:-}
case "$action" in
  setup|drop-burst|status|reset|cleanup) [[ $# == 1 ]] || usage ;;
  seed) [[ $# == 2 && ( $2 == Balanced || $2 == WhenEmptyOrUnderutilized ) ]] || usage ;;
  collect) [[ $# == 2 && $2 =~ ^[a-z0-9][a-z0-9-]*$ ]] || usage ;;
  *) usage ;;
esac

source "$(dirname -- "${BASH_SOURCE[0]}")/karpenter-env.sh"
pool=balanced-lab
namespace=balanced-lab
selector=karpenter.sh/nodepool=balanced-lab

status() {
  date -u '+%Y-%m-%dT%H:%M:%SZ'
  kubectl get nodepool "$pool" \
    -o 'custom-columns=POOL:.metadata.name,POLICY:.spec.disruption.consolidationPolicy,DELAY:.spec.disruption.consolidateAfter'
  kubectl get nodeclaims -l "$selector"
  kubectl get nodes -l "$selector" -L node.kubernetes.io/instance-type
  kubectl -n "$namespace" get deployments
  kubectl -n "$namespace" get pods -o wide
}

wait_for_empty_pool() {
  local claims
  claims=$(kubectl get nodeclaims -l "$selector" -o name)
  if [[ -n "$claims" ]]; then
    kubectl wait --for=delete nodeclaims -l "$selector" --timeout=6m
  fi
}

reset_workloads() {
  kubectl -n "$namespace" scale deployment/steady deployment/burst --replicas=0
  wait_for_empty_pool
}

case "$action" in
  setup)
    [[ -z "$(kubectl get nodepool "$pool" --ignore-not-found -o name)" ]] ||
      { echo "Comparison pool already exists. Inspect status before continuing." >&2; exit 1; }
    kubectl wait --for=condition=Ready ec2nodeclass/karpenter-default --timeout=3m
    kubectl apply -f kubernetes/karpenter-balanced/nodepool.yaml
    kubectl wait --for=condition=Ready "nodepool/$pool" --timeout=3m
    kubectl apply -f kubernetes/karpenter-balanced/workloads.yaml
    ;;
  seed)
    [[ -z "$(kubectl get nodeclaims -l "$selector" -o name)" ]] &&
      [[ "$(kubectl -n "$namespace" get deployment steady burst -o jsonpath='{range .items[*]}{.spec.replicas}{end}')" == 00 ]] ||
      { echo "Trial must start with zero replicas and no comparison NodeClaims. Inspect or reset." >&2; exit 1; }
    printf '{"spec":{"disruption":{"consolidationPolicy":"%s"}}}\n' "$2" > "$kubeconfig_dir/policy.json"
    patch_file="$kubeconfig_dir/policy.json"
    if command -v cygpath >/dev/null 2>&1; then patch_file=$(cygpath -am "$patch_file"); fi
    # The sourced environment helper removes only the generated kubeconfig by default.
    trap 'rm -f -- "$kubeconfig_dir/config" "$kubeconfig_dir/policy.json"; rmdir -- "$kubeconfig_dir"' EXIT
    kubectl patch nodepool "$pool" --type=merge --patch-file "$patch_file"
    kubectl -n "$namespace" scale deployment/burst --replicas=1
    kubectl -n "$namespace" rollout status deployment/burst --timeout=5m
    kubectl -n "$namespace" scale deployment/steady --replicas=3
    kubectl -n "$namespace" rollout status deployment/steady --timeout=4m
    status
    ;;
  drop-burst)
    if [[ "$(kubectl get nodes -l "$selector" -o jsonpath='{.items[*].metadata.labels.node\.kubernetes\.io/instance-type}')" != c6a.2xlarge ]]; then
      echo "Starting capacity is not one c6a.2xlarge. Record the placement before comparing policies." >&2
      exit 1
    fi
    burst_node=$(kubectl -n "$namespace" get pod -l app=burst -o jsonpath='{.items[0].spec.nodeName}')
    steady_nodes=$(kubectl -n "$namespace" get pod -l app=steady -o jsonpath='{range .items[*]}{.spec.nodeName}{" "}{end}')
    [[ -n "$burst_node" && "$steady_nodes" == "$burst_node $burst_node $burst_node " ]] ||
      { echo "Expected all three steady Pods on the burst node. Inspect status before comparison." >&2; exit 1; }
    date -u '+Burst scaled to zero at %Y-%m-%dT%H:%M:%SZ'
    kubectl -n "$namespace" scale deployment/burst --replicas=0
    ;;
  status) status ;;
  collect)
    mkdir -p .balanced-lab/evidence
    snapshot=".balanced-lab/evidence/$(date -u +%Y%m%dT%H%M%SZ)-$2"
    mkdir "$snapshot"
    status > "$snapshot/status.txt"
    kubectl get nodepool "$pool" -o json > "$snapshot/nodepool.json"
    kubectl get nodeclaims -l "$selector" -o json > "$snapshot/nodeclaims.json"
    kubectl -n "$namespace" get pods -o json > "$snapshot/pods.json"
    kubectl get events -A -o json > "$snapshot/events.json"
    kubectl logs -n karpenter -l app.kubernetes.io/name=karpenter --prefix --since=30m --tail=4000 > "$snapshot/controller.log"
    printf '%s\n' "Private evidence saved to $snapshot"
    ;;
  reset) reset_workloads ;;
  cleanup)
    if [[ -n "$(kubectl get namespace "$namespace" --ignore-not-found -o name)" ]]; then
      kubectl delete namespace "$namespace" --timeout=5m
    fi
    kubectl delete nodepool "$pool" --ignore-not-found --timeout=8m
    wait_for_empty_pool
    ;;
esac
