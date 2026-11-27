variable "region" {
  type        = string
  default     = "eu-west-1"
  description = "Target AWS region"
}

variable "cluster_name" {
  type        = string
  default     = "demo-cluster"
  description = "EKS cluster name, also used for IAM and interruption resources"

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9-]{0,42}$", var.cluster_name))
    error_message = "Use 1-43 ASCII letters, digits, or hyphens, starting with a letter."
  }
}

variable "global_tags" {
  type = map(string)
  default = {
    "ManagedBy"   = "Terraform"
    "Environment" = "dev"
  }
}
