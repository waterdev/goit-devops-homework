output "s3_bucket_name" {
  description = "Назва S3-бакета для стейту."
  value       = module.s3_backend.s3_bucket_name
}

output "dynamodb_table_name" {
  description = "Назва таблиці DynamoDB для блокування."
  value       = module.s3_backend.dynamodb_table_name
}

output "aws_region" {
  description = "Регіон бекенду."
  value       = var.aws_region
}
