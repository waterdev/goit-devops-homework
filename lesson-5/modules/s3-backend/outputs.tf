output "s3_bucket_name" {
  description = "Назва S3-бакета для стейту."
  value       = aws_s3_bucket.terraform_state.bucket
}

output "dynamodb_table_name" {
  description = "Назва таблиці DynamoDB для блокування."
  value       = aws_dynamodb_table.terraform_locks.name
}

output "s3_bucket_url" {
  description = "S3 URI бакета для стейту."
  value       = "s3://${aws_s3_bucket.terraform_state.bucket}"
}
