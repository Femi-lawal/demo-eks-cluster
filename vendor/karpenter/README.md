# Karpenter release infrastructure

`cloudformation-v1.14.4.yaml` is the unmodified AWS provider template from the [v1.14.4 tag](https://github.com/aws/karpenter-provider-aws/blob/v1.14.4/website/content/en/preview/getting-started/getting-started-with-karpenter/cloudformation.yaml), distributed under the included Apache 2.0 license. Its SHA-256 with LF line endings is `7ffeb01f04b5da482ef43087830de00a476098416e3b4576c38239ef1b0bef4b`.

Terraform appends CloudFormation outputs for use by the controller role, EKS access entry, and install script. When changing the Karpenter pin, update the vendored template and review the outputs and policy attachments against the new release.
