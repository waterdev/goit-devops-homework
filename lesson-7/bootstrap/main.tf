terraform {
  required_version = "~> 1.14.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

variable "aws_region" {
  type    = string
  default = "eu-north-1"
}

variable "aws_account_id" {
  type = string
}

variable "bucket_name" {
  type = string
}

variable "table_name" {
  type = string
}

provider "aws" {
  region              = var.aws_region
  allowed_account_ids = [var.aws_account_id]
}

module "s3_backend" {
  source = "../modules/s3-backend"

  bucket_name = var.bucket_name
  table_name  = var.table_name
}
