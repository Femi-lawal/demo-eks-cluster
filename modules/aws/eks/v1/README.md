# Amazon EKS Terraform module

The module creates an EKS cluster, a security group for worker nodes, optional managed node groups and EKS add-ons, and an OIDC provider for IRSA. It uses the EKS access API and grants the cluster administrator role access through an EKS access policy. It does not manage `aws-auth`.

See the [root example](../../../../eks.tf) for wiring the EKS and VPC modules together. The Karpenter node access entry and roles live in [the root Karpenter configuration](../../../../karpenter.tf).

| Input | Purpose |
| --- | --- |
| `region`, `vpc_id`, `cluster_name` | Target AWS region, VPC, and cluster name. |
| `public_subnets`, `private_subnets` | EKS control plane subnets. The managed node groups use the private subnets. |
| `eks_cluster_version` | Kubernetes version to request from EKS. |
| `managed_node_groups` | Names, instance types, scaling settings, and optional labels for managed groups. |
| `default_ami_type`, `default_capacity_type` | Managed group defaults, AL2023 x86_64 and On-Demand. |
| `node_security_group_tags` | Tags on the worker security group only. The Karpenter lab uses this for `karpenter.sh/discovery`. |
| `cluster_addons`, `enabled_cluster_log_types` | EKS managed add-ons and control plane log types. |

The root lab consumes the cluster ARN and ID plus the OIDC provider ARN and URL. See [outputs.tf](outputs.tf) for the full module outputs.
