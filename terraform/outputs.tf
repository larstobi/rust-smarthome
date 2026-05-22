output "iam_user_arn" {
  description = "ARN of the Terraform admin IAM user"
  value       = aws_iam_user.terraform_admin.arn
}

output "access_key_id" {
  description = "Access key ID for the Terraform admin user"
  value       = aws_iam_access_key.terraform_admin.id
}

output "secret_access_key" {
  description = "Secret access key for the Terraform admin user"
  value       = aws_iam_access_key.terraform_admin.secret
  sensitive   = true
}

output "codecommit_clone_url_http" {
  description = "HTTP clone URL for the CodeCommit repository"
  value       = aws_codecommit_repository.smarthome.clone_url_http
}

output "codecommit_clone_url_ssh" {
  description = "SSH clone URL for the CodeCommit repository"
  value       = aws_codecommit_repository.smarthome.clone_url_ssh
}

output "ssh_key_id" {
  description = "SSH key ID to use in ~/.ssh/config for CodeCommit"
  value       = aws_iam_user_ssh_key.terraform_admin.ssh_public_key_id
}
