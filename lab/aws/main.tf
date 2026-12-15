variable "aws_account_id" {
  type        = string
  description = "Dedicated Signal Echo Security AWS account ID."

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "Use the dedicated 12-digit AWS account ID."
  }
}

provider "aws" {
  region              = "eu-central-1"
  allowed_account_ids = [var.aws_account_id]

  default_tags {
    tags = {
      Project     = "Signal Echo"
      Environment = "synthetic-dr-lab"
    }
  }
}

resource "aws_dynamodb_table" "alerts" {
  name           = "signal-echo-lab-alerts"
  table_class    = "STANDARD"
  billing_mode   = "PROVISIONED"
  hash_key       = "id"
  read_capacity  = 1
  write_capacity = 1

  attribute {
    name = "id"
    type = "S"
  }
}

output "alerts_table_name" {
  value = aws_dynamodb_table.alerts.name
}
