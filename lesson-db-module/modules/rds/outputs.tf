output "endpoint" {
  description = "DNS адреса writer або RDS instance."
  value       = var.use_aurora ? aws_rds_cluster.aurora[0].endpoint : aws_db_instance.standard[0].address
}

output "reader_endpoint" {
  description = "DNS адреса reader Aurora."
  value       = var.use_aurora ? aws_rds_cluster.aurora[0].reader_endpoint : null
}

output "port" {
  description = "Порт бази даних."
  value       = local.port
}

output "engine_version" {
  description = "Вибрана версія engine."
  value       = data.aws_rds_engine_version.selected.version
}

output "parameter_group" {
  description = "Ім’я parameter group інстансу."
  value       = aws_db_parameter_group.instance.name
}

output "cluster_parameter_group" {
  description = "Ім’я cluster parameter group Aurora."
  value       = var.use_aurora ? aws_rds_cluster_parameter_group.aurora[0].name : null
}

output "subnet_group" {
  description = "DB subnet group."
  value       = aws_db_subnet_group.default.name
}

output "security_group_id" {
  description = "Security Group бази."
  value       = aws_security_group.rds.id
}

output "master_secret_arn" {
  description = "ARN керованого секрету адміністратора; без значення пароля."
  value       = var.use_aurora ? aws_rds_cluster.aurora[0].master_user_secret[0].secret_arn : aws_db_instance.standard[0].master_user_secret[0].secret_arn
}
