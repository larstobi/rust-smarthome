variable "region" {
  description = "AWS region"
  type        = string
  default     = "eu-central-1"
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

variable "temperature_ingest_zip" {
  description = "Path to the compiled Lambda zip for temperature-ingest (bootstrap binary)"
  type        = string
  default     = "../target/lambda/temperature-ingest/bootstrap.zip"
}
