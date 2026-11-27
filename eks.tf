locals {
  eks_version = "1.36"
}

module "eks" {
  source = "./modules/aws/eks/v1"

  region                = var.region
  cluster_name          = var.cluster_name
  private_subnets       = module.vpc.private_subnets
  public_subnets        = module.vpc.public_subnets
  vpc_id                = module.vpc.vpc_id
  eks_cluster_version   = local.eks_version
  default_ami_type      = "AL2023_x86_64_STANDARD"
  default_capacity_type = "ON_DEMAND"
  cluster_addons        = ["vpc-cni", "kube-proxy", "coredns"]

  managed_node_groups = {
    system = {
      name           = "system"
      desired_size   = 2
      min_size       = 2
      max_size       = 2
      instance_types = ["t3a.medium"]
      labels = {
        "workload-tier" = "system"
      }
    }
  }

  node_security_group_tags = {
    "karpenter.sh/discovery" = var.cluster_name
  }
}
