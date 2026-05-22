terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
  required_version = ">= 1.3.0"

  backend "s3" {
    bucket         = "rust-smarthome-tfstate"
    key            = "terraform.tfstate"
    region         = "eu-central-1"
    encrypt        = true
    dynamodb_table = "rust-smarthome-tflock"
  }
}

provider "aws" {
  region = var.region
}

resource "aws_iam_user" "terraform_admin" {
  name = var.iam_username
  path = "/"

  tags = {
    ManagedBy = "terraform"
    Purpose   = "terraform-automation"
  }
}

resource "aws_iam_user_policy_attachment" "admin_policy" {
  user       = aws_iam_user.terraform_admin.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

resource "aws_iam_access_key" "terraform_admin" {
  user = aws_iam_user.terraform_admin.name
}

resource "aws_codecommit_repository" "smarthome" {
  repository_name = var.repo_name
  description     = "Smart Home backend source repository"

  tags = {
    ManagedBy = "terraform"
    Project   = "smarthome"
  }
}

resource "aws_iam_user_ssh_key" "terraform_admin" {
  username   = aws_iam_user.terraform_admin.name
  encoding   = "SSH"
  public_key = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQCxYZOv+aslzSg30V9Oy0uKNfMdziesV/Z7f0Mrnn3yJ3YZHD//n0vBOQn5P31299eSNmPZ1kKsK6k5JDwcYgXboFmyns2xFEYNipQlsTwLCoFy8uzcod+kH1OEol2KE1I1WvSrU/Iusj6hDiSDGEMjuOzxiBZgVI9vg5MPBTjLrO5dsQLIb/MSeFzKrndLFFhrLT9zAcv59eyQ8R/Ww8ehOxth+SWyOm/U6BSY7Xix3cNgVYsu3ZN3xd1PWhtHlKnWPOq7KS8lmYkX3s9mfh1TKKWxU7gYqqXfs/kBaidLkeVNSfymVz6r9L4P4cyma6dntWoWt8VeWv3cFNy03ydB/vsHWa+TayHrdNRb82Mg78NS+xA7nwrLG/ObPGMoMwp6MvJn9AUJqHUbs+634eVXbpHLVPkVhdjQ6c50VHOhHY893iHMbTRLLcr1Sj1lI5uib3z97JlDtXtMpB5GKILgvEgR1+Btk2EmLkEPgr4Wi+GL3QOFzZGo00TYEHkv+J40clhjDFSpoI8kgwVXE48LhGrlxG9HkhE8762SQUGzpFKgG7nnV0hX2WB1QlOd77ihPYBZPz7h2PO5RS3zAeC5vAiPGKQOXNzYnehMRYLEglf4eABLpkPWFTRwrh5OUwJKDpzYYFaaR9L50JJBSW8HPQl8ntWjXH+NKX1VgrUEUQ== larstobi@codecommit"
}
