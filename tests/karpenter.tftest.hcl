mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = {
      names = ["eu-west-1a", "eu-west-1b", "eu-west-1c"]
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
      arn        = "arn:aws:iam::123456789012:role/demo-admin"
    }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
}
mock_provider "tls" {}

run "lab_wiring" {
  command = plan

  assert {
    condition     = local.eks_version == "1.36" && output.karpenter_version == "1.14.4" && output.karpenter_ami_alias == "al2023@v20261119"
    error_message = "Review the AMI, charts, release template, and documentation together when changing the version pins."
  }

  assert {
    condition     = aws_eks_access_entry.karpenter_nodes.type == "EC2_LINUX"
    error_message = "The node IAM role must have a Linux node access entry, not a human access policy."
  }

  assert {
    condition     = length(aws_iam_role_policy_attachment.karpenter) == 5
    error_message = "The controller must attach the required release-matched policies."
  }

  # Strip CloudFormation's short intrinsic tags just for YAML parsing in this test.
  assert {
    condition     = yamldecode(replace(aws_cloudformation_stack.karpenter.template_body, "/!(Sub|Ref|GetAtt) +/", "")).Outputs.InterruptionQueueName.Value == "KarpenterInterruptionQueue.QueueName"
    error_message = "The rendered upstream stack must expose the queue name under a top-level Outputs section."
  }

  assert {
    condition     = yamldecode(replace(aws_cloudformation_stack.karpenter.template_body, "/!(Sub|Ref|GetAtt) +/", "")).Resources.SpotInterruptionRule.Properties.Targets[0].Arn == "KarpenterInterruptionQueue.Arn"
    error_message = "The upstream stack must route Spot interruption warnings to the controller's queue."
  }
}
