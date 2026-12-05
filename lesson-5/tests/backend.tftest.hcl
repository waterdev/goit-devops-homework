mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = { names = ["us-west-2a", "us-west-2b", "us-west-2c"] }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
}

variables {
  bucket_name = "goit-terraform-state-test"
  table_name  = "terraform-locks-test"
}

run "bootstrap_outputs" {
  command = plan

  variables {
    aws_account_id = "123456789012"
  }

  assert {
    condition     = output.s3_bucket_name == var.bucket_name && output.dynamodb_table_name == var.table_name && output.aws_region == "us-west-2"
    error_message = "The root module must expose the bucket, table and region used by the backend."
  }
}

run "module_protects_state_and_configures_locking" {
  command = plan

  module {
    source = "./modules/s3-backend"
  }

  assert {
    condition = alltrue([
      aws_s3_bucket_versioning.terraform_state_versioning.versioning_configuration[0].status == "Enabled",
      aws_s3_bucket_ownership_controls.terraform_state_ownership.rule[0].object_ownership == "BucketOwnerEnforced",
      aws_s3_bucket_public_access_block.terraform_state.block_public_acls,
      aws_s3_bucket_public_access_block.terraform_state.block_public_policy,
      aws_s3_bucket_public_access_block.terraform_state.ignore_public_acls,
      aws_s3_bucket_public_access_block.terraform_state.restrict_public_buckets,
      one(aws_s3_bucket_server_side_encryption_configuration.terraform_state.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "AES256",
    ])
    error_message = "State objects must be encrypted, versioned and protected from public access."
  }

  assert {
    condition = (
      aws_dynamodb_table.terraform_locks.hash_key == "LockID"
      && one(aws_dynamodb_table.terraform_locks.attribute).type == "S"
      && aws_dynamodb_table.terraform_locks.billing_mode == "PAY_PER_REQUEST"
    )
    error_message = "DynamoDB must use a string LockID partition key and on-demand billing."
  }
}
