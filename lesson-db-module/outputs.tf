output "endpoint" {
  description = "DNS адреса writer або RDS instance."
  value       = module.rds.endpoint
}

output "reader_endpoint" {
  description = "DNS адреса reader Aurora."
  value       = module.rds.reader_endpoint
}

output "port" {
  description = "Порт бази даних."
  value       = module.rds.port
}

output "engine_version" {
  description = "Вибрана версія engine."
  value       = module.rds.engine_version
}

output "parameter_group" {
  description = "Ім’я parameter group інстансу."
  value       = module.rds.parameter_group
}

output "cluster_parameter_group" {
  description = "Ім’я cluster parameter group Aurora."
  value       = module.rds.cluster_parameter_group
}

output "subnet_group" {
  description = "DB subnet group."
  value       = module.rds.subnet_group
}

output "security_group_id" {
  description = "Security Group бази."
  value       = module.rds.security_group_id
}

output "master_secret_arn" {
  description = "ARN керованого секрету адміністратора; без значення пароля."
  value       = module.rds.master_secret_arn
}
