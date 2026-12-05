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

output "s3_bucket_url" {
  description = "S3 URI бакета для стейту."
  value       = module.s3_backend.s3_bucket_url
}

output "vpc_id" {
  description = "Ідентифікатор VPC."
  value       = module.vpc.vpc_id
}

output "public_subnet_ids" {
  description = "Ідентифікатори публічних підмереж."
  value       = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  description = "Ідентифікатори приватних підмереж."
  value       = module.vpc.private_subnet_ids
}

output "nat_gateway_id" {
  description = "Ідентифікатор NAT Gateway."
  value       = module.vpc.nat_gateway_id
}

output "ecr_repository_url" {
  description = "URL приватного ECR-репозиторію."
  value       = module.ecr.repository_url
}
