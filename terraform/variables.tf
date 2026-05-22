variable "region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "iam_username" {
  description = "Name of the IAM user for Terraform"
  type        = string
  default     = "terraform-admin"
}

variable "repo_name" {
  description = "Name of the CodeCommit repository"
  type        = string
  default     = "rust-smarthome"
}
