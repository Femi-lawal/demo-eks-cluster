#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/karpenter-env.sh"

KARPENTER_VERSION=$(terraform output -raw karpenter_version)
CONTROLLER_ROLE_ARN=$(terraform output -raw karpenter_controller_role_arn)
NODE_ROLE_NAME=$(terraform output -raw karpenter_node_role_name)
QUEUE_NAME=$(terraform output -raw karpenter_interruption_queue_name)
AMI_ALIAS=$(terraform output -raw karpenter_ami_alias)

helm upgrade --install karpenter-crd oci://public.ecr.aws/karpenter/karpenter-crd \
  --version "$KARPENTER_VERSION" --namespace karpenter --create-namespace --wait
kubectl wait --for=condition=Established --timeout=120s \
  crd/ec2nodeclasses.karpenter.k8s.aws crd/nodepools.karpenter.sh crd/nodeclaims.karpenter.sh

helm upgrade --install karpenter oci://public.ecr.aws/karpenter/karpenter \
  --version "$KARPENTER_VERSION" --namespace karpenter --skip-crds --wait --timeout 5m \
  --values - <<EOF
replicas: 2
nodeSelector:
  workload-tier: system
serviceAccount:
  create: true
  name: karpenter
  annotations:
    eks.amazonaws.com/role-arn: "$CONTROLLER_ROLE_ARN"
settings:
  clusterName: "$CLUSTER_NAME"
  eksControlPlane: true
  interruptionQueue: "$QUEUE_NAME"
controller:
  resources:
    requests:
      cpu: 500m
      memory: 512Mi
EOF
kubectl rollout status deployment/karpenter -n karpenter --timeout=300s

kubectl apply -f - <<EOF
apiVersion: karpenter.k8s.aws/v1
kind: EC2NodeClass
metadata:
  name: karpenter-default
spec:
  role: "$NODE_ROLE_NAME"
  amiSelectorTerms:
    - alias: "$AMI_ALIAS"
  subnetSelectorTerms:
    - tags:
        karpenter.sh/discovery: "$CLUSTER_NAME"
  securityGroupSelectorTerms:
    - tags:
        karpenter.sh/discovery: "$CLUSTER_NAME"
EOF
kubectl wait --for=condition=Ready ec2nodeclass/karpenter-default --timeout=300s

kubectl apply -f kubernetes/karpenter/nodepool.yaml
kubectl wait --for=condition=Ready nodepool/karpenter-general-purpose --timeout=300s
kubectl apply -f kubernetes/karpenter/test-deployment.yaml

echo "Karpenter, its NodeClass, and its NodePool are ready. Run bash scripts/test_karpenter.sh to test scale-up."
