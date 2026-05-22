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

# ---------------------------------------------------------------------------
# DynamoDB — temperature time-series storage
#
# Key design:
#   Partition key : room         (string) — e.g. "living_room"
#   Sort key      : timestamp_ms (number) — Unix ms, sorts chronologically
#
# This lets you query all readings for a room in any time range efficiently
# using a KeyConditionExpression on the sort key.
#
# TTL attribute "expires_at" (Unix seconds) enables automatic expiry of old
# records at no extra cost — set retention in the Lambda via env var.
# ---------------------------------------------------------------------------

resource "aws_dynamodb_table" "temperatures" {
  name         = "smarthome-temperatures"
  billing_mode = "PAY_PER_REQUEST" # on-demand — zero cost when idle

  hash_key  = "room"
  range_key = "timestamp_ms"

  attribute {
    name = "room"
    type = "S"
  }

  attribute {
    name = "timestamp_ms"
    type = "N"
  }

  # Automatic expiry of old records (TTL field set by the Lambda)
  ttl {
    attribute_name = "expires_at"
    enabled        = true
  }

  tags = {
    ManagedBy = "terraform"
    Project   = "smarthome"
  }
}

# ---------------------------------------------------------------------------
# IAM role for the Lambda function
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "lambda_assume_role" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "temperature_ingest" {
  name               = "smarthome-temperature-ingest"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json

  tags = {
    ManagedBy = "terraform"
    Project   = "smarthome"
  }
}

# Allow Lambda to write logs to CloudWatch
resource "aws_iam_role_policy_attachment" "lambda_basic_execution" {
  role       = aws_iam_role.temperature_ingest.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Allow Lambda to write items to the temperatures table
data "aws_iam_policy_document" "dynamodb_write" {
  statement {
    actions = [
      "dynamodb:PutItem",
    ]
    resources = [aws_dynamodb_table.temperatures.arn]
  }
}

resource "aws_iam_policy" "dynamodb_write" {
  name   = "smarthome-dynamodb-write-temperatures"
  policy = data.aws_iam_policy_document.dynamodb_write.json
}

resource "aws_iam_role_policy_attachment" "dynamodb_write" {
  role       = aws_iam_role.temperature_ingest.name
  policy_arn = aws_iam_policy.dynamodb_write.arn
}

# ---------------------------------------------------------------------------
# Lambda function — temperature-ingest
# The zip is built by `cargo build --release` + zip; path is configurable.
# ---------------------------------------------------------------------------

resource "aws_lambda_function" "temperature_ingest" {
  function_name = "smarthome-temperature-ingest"
  role          = aws_iam_role.temperature_ingest.arn

  # Lambda custom runtime (provided.al2023) runs the "bootstrap" binary
  runtime  = "provided.al2023"
  handler  = "bootstrap"
  filename = var.temperature_ingest_zip

  # Architecture — x86_64 matches the default Rust target; change to
  # "arm64" if you cross-compile for Graviton (cheaper per-invocation cost).
  architectures = ["x86_64"]

  environment {
    variables = {
      DYNAMODB_TABLE = aws_dynamodb_table.temperatures.name
      # How many days to retain temperature records before TTL expiry.
      # Set to 0 to disable TTL (records kept forever).
      RETENTION_DAYS = "365"
      RUST_LOG       = "info"
    }
  }

  tags = {
    ManagedBy = "terraform"
    Project   = "smarthome"
  }
}

# ---------------------------------------------------------------------------
# IoT Core — rule that forwards temperature MQTT messages to Lambda
#
# Sensors publish to:  smarthome/sensors/+/temperature
# where + is the room identifier, e.g. smarthome/sensors/living_room/temperature
#
# The IoT SQL query extracts the fields and adds the room from the topic.
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "iot_assume_role" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["iot.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "iot_temperature_rule" {
  name               = "smarthome-iot-temperature-rule"
  assume_role_policy = data.aws_iam_policy_document.iot_assume_role.json

  tags = {
    ManagedBy = "terraform"
    Project   = "smarthome"
  }
}

data "aws_iam_policy_document" "iot_invoke_lambda" {
  statement {
    actions   = ["lambda:InvokeFunction"]
    resources = [aws_lambda_function.temperature_ingest.arn]
  }
}

resource "aws_iam_role_policy" "iot_invoke_lambda" {
  name   = "smarthome-iot-invoke-lambda"
  role   = aws_iam_role.iot_temperature_rule.id
  policy = data.aws_iam_policy_document.iot_invoke_lambda.json
}

resource "aws_iot_topic_rule" "temperature" {
  name        = "smarthome_temperature_ingest"
  description = "Route temperature sensor readings to the ingest Lambda"
  enabled     = true

  # Sensors publish JSON payloads; the SQL query passes the full message
  # through and injects the room name extracted from the topic segment.
  sql         = "SELECT *, topic(3) AS room FROM 'smarthome/sensors/+/temperature'"
  sql_version = "2016-03-23"

  lambda {
    function_arn = aws_lambda_function.temperature_ingest.arn
  }

  tags = {
    ManagedBy = "terraform"
    Project   = "smarthome"
  }
}

# Grant IoT Core permission to invoke the Lambda
resource "aws_lambda_permission" "iot_invoke_temperature_ingest" {
  statement_id  = "AllowIoTCoreInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.temperature_ingest.function_name
  principal     = "iot.amazonaws.com"
  source_arn    = aws_iot_topic_rule.temperature.arn
}
