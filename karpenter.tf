locals {
  karpenter_version   = "1.14.4"
  karpenter_ami_alias = "al2023@v20261119"
  oidc_issuer         = trimprefix(module.eks.oidc_provider_url, "https://")

  # Zonal Shift is not enabled in this lab, so its optional policy is not attached.
  karpenter_policy_outputs = {
    EKSIntegration    = "EKSIntegrationPolicyArn"
    IAMIntegration    = "IAMIntegrationPolicyArn"
    Interruption      = "InterruptionPolicyArn"
    NodeLifecycle     = "NodeLifecyclePolicyArn"
    ResourceDiscovery = "ResourceDiscoveryPolicyArn"
  }
}

# Use the policy documents and interruption infrastructure shipped with this
# Karpenter release. Append outputs so Terraform can reference the AWS resources
# without duplicating their physical names.
resource "aws_cloudformation_stack" "karpenter" {
  name         = "${var.cluster_name}-karpenter"
  capabilities = ["CAPABILITY_NAMED_IAM"]
  parameters   = { ClusterName = module.eks.cluster_id }

  template_body = <<-YAML
    ${trimspace(file("${path.module}/vendor/karpenter/cloudformation-v${local.karpenter_version}.yaml"))}
    Outputs:
      NodeRoleName:
        Value: !Ref KarpenterNodeRole
      NodeRoleArn:
        Value: !GetAtt KarpenterNodeRole.Arn
      InterruptionQueueName:
        Value: !GetAtt KarpenterInterruptionQueue.QueueName
      EKSIntegrationPolicyArn:
        Value: !Ref EKSIntegrationPolicy
      IAMIntegrationPolicyArn:
        Value: !Ref IAMIntegrationPolicy
      InterruptionPolicyArn:
        Value: !Ref InterruptionPolicy
      NodeLifecyclePolicyArn:
        Value: !Ref NodeLifecyclePolicy
      ResourceDiscoveryPolicyArn:
        Value: !Ref ResourceDiscoveryPolicy
  YAML
}

data "aws_iam_policy_document" "karpenter_assume_role_policy" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [module.eks.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_issuer}:sub"
      values   = ["system:serviceaccount:karpenter:karpenter"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_issuer}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "karpenter_controller_role" {
  name               = "${var.cluster_name}-karpenter-controller"
  assume_role_policy = data.aws_iam_policy_document.karpenter_assume_role_policy.json
}

resource "aws_iam_role_policy_attachment" "karpenter" {
  for_each = local.karpenter_policy_outputs

  role       = aws_iam_role.karpenter_controller_role.name
  policy_arn = aws_cloudformation_stack.karpenter.outputs[each.value]
}

resource "aws_eks_access_entry" "karpenter_nodes" {
  cluster_name  = module.eks.cluster_id
  principal_arn = aws_cloudformation_stack.karpenter.outputs["NodeRoleArn"]
  type          = "EC2_LINUX"
}
