output "aws_region" {
  description = "AWS region of the lab cluster"
  value       = var.region
}

output "cluster_name" {
  description = "Name of the lab cluster"
  value       = module.eks.cluster_id
}

output "karpenter_controller_role_arn" {
  description = "Controller IAM role ARN for the annotated service account"
  value       = aws_iam_role.karpenter_controller_role.arn
  depends_on  = [aws_iam_role_policy_attachment.karpenter]
}

output "karpenter_node_role_name" {
  description = "IAM role name for EC2NodeClass spec.role"
  value       = aws_cloudformation_stack.karpenter.outputs["NodeRoleName"]
  depends_on  = [aws_eks_access_entry.karpenter_nodes]
}

output "karpenter_interruption_queue_name" {
  description = "SQS queue polled for interruption events"
  value       = aws_cloudformation_stack.karpenter.outputs["InterruptionQueueName"]
}

output "karpenter_version" {
  description = "Version used for both Karpenter OCI charts and their AWS dependencies"
  value       = local.karpenter_version
}

output "karpenter_ami_alias" {
  description = "Pinned AL2023 AMI alias for Karpenter nodes"
  value       = local.karpenter_ami_alias
}

output "cluster_arn" {
  description = "Expected kubeconfig context and ARN of the lab cluster"
  value       = module.eks.cluster_arn
}
