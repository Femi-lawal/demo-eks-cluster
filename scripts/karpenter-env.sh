#!/usr/bin/env bash
# Sourced by the lab scripts. Use only the cluster recorded in this Terraform state.
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
REGION=$(terraform output -raw aws_region)
CLUSTER_NAME=$(terraform output -raw cluster_name)
CLUSTER_ARN=$(terraform output -raw cluster_arn)

kubeconfig_dir=$(mktemp -d)
trap 'rm -f -- "$kubeconfig_dir/config"; rmdir -- "$kubeconfig_dir"' EXIT
kubeconfig="$kubeconfig_dir/config"
# Windows-native AWS CLI, Helm and kubectl need a native path from Git Bash.
if command -v cygpath >/dev/null 2>&1; then
  kubeconfig=$(cygpath -am "$kubeconfig")
fi
export KUBECONFIG="$kubeconfig"
aws eks update-kubeconfig --region "$REGION" --name "$CLUSTER_NAME" \
  --kubeconfig "$KUBECONFIG" --dry-run > "$kubeconfig_dir/config"

if [[ "$(kubectl config current-context)" != "$CLUSTER_ARN" ]]; then
  echo "The AWS CLI did not select the cluster ARN in Terraform state. Check your AWS account and region." >&2
  exit 1
fi
