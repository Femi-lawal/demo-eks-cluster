# Karpenter on Amazon EKS with Terraform

This branch accompanies the [Karpenter walkthrough on DEV](https://dev.to/aws-builders/navigating-aws-eks-with-terraform-configuring-karpenter-for-just-in-time-node-provisioning-5g45). It targets a **new, dedicated lab cluster**, not an in-place upgrade. Use fresh Terraform state and a unique cluster name if the old lab is still running.

- EKS **1.36** and two managed On-Demand AL2023 system nodes.
- Karpenter **1.14.4 LTS**, installed from public ECR along with the matching CRD chart.
- A v1 NodePool and EC2NodeClass with the pinned `al2023@v20261119` alias, a dedicated node role, and an EKS access entry.
- A Terraform-managed CloudFormation stack using the vendored release template for scoped IAM policies and EventBridge-to-SQS interruption delivery.

Terraform defaults to `eu-west-1` and `demo-cluster`. Set `region` and `cluster_name` in `terraform.tfvars` to override them. Use the same AWS account for Terraform and AWS CLI. You need Terraform 1.5.1+, AWS CLI v2, Bash (Git Bash on Windows), an OCI-capable Helm, and kubectl compatible with EKS 1.36.

## Balanced consolidation follow-up

This branch adds a two-policy experiment without changing the original empty-node demo. Start with the [article walkthrough](docs/karpenter-balanced-devto.md). The [capture plan](docs/karpenter-balanced-capture-plan.md) marks the console checks to make before changing state.

To check the recorded result without AWS, use Python 3 from this checkout:

~~~bash
python3 scripts/check-balanced-evidence.py
~~~

The script reads the [redacted trial evidence](evidence/karpenter-balanced.json) and compares the NodeClaim and Pod aliases with the recorded Balanced decision.

## Run the lab

```bash
terraform init
terraform plan
terraform apply

bash scripts/deploy_karpenter.sh
bash scripts/test_karpenter.sh
bash scripts/cleanup_karpenter_test.sh
```

The scripts target the cluster in the current Terraform state with a temporary kubeconfig. For interactive inspection:

```bash
aws eks update-kubeconfig --region "$(terraform output -raw aws_region)" --name "$(terraform output -raw cluster_name)"
kubectl get nodes -L workload-tier,karpenter.sh/nodepool
kubectl get nodeclaims
```

The controller runs on the system group. The test Pods select the application pool and tolerate its taint. The pool is On-Demand by default. Test Spot interruption handling separately in disposable staging with [AWS FIS](https://docs.aws.amazon.com/fis/latest/userguide/fis-tutorial-spot-interruptions.html).

In production, use Terraform’s `helm_release` or GitOps to manage the charts and custom resources declaratively. Install the CRDs before applying a NodePool or EC2NodeClass.

## Validate locally

Run `terraform fmt -check -recursive`, `terraform validate`, and `terraform test` (Terraform 1.7+ for mock providers). The tests do not deploy resources.

## Clean up

```bash
bash scripts/delete_all.sh
terraform destroy
```

The first command waits for the lab’s NodeClaims while the controller is running, then uninstalls the controller. Terraform destroys the cluster and the AWS interruption infrastructure. Review the destroy plan before confirming.
