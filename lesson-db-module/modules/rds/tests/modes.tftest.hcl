mock_provider "aws" {}

variables {
  name               = "test-db"
  vpc_id             = "vpc-12345678"
  subnet_private_ids = ["subnet-11111111", "subnet-22222222"]
  allowed_cidrs      = ["10.0.0.0/16"]
}

run "postgres_rds" {
  command = plan

  override_data {
    target = data.aws_rds_engine_version.selected
    values = { version = "18.3", parameter_group_family = "postgres18" }
  }

  assert {
    condition     = length(aws_db_instance.standard) == 1 && length(aws_rds_cluster.aurora) == 0
    error_message = "RDS mode must create exactly one DB instance."
  }
  assert {
    condition     = aws_db_instance.standard[0].port == 5432 && aws_db_instance.standard[0].storage_encrypted && !aws_db_instance.standard[0].publicly_accessible
    error_message = "PostgreSQL instance must be private, encrypted, and use port 5432."
  }
  assert {
    condition     = aws_db_instance.standard[0].manage_master_user_password && aws_db_instance.standard[0].deletion_protection && !aws_db_instance.standard[0].skip_final_snapshot
    error_message = "Production defaults must manage secrets and protect data."
  }
  assert {
    condition     = contains([for p in aws_db_parameter_group.instance.parameter : p.name], "work_mem")
    error_message = "PostgreSQL parameters missing."
  }
}

run "postgres_aurora" {
  command = plan
  variables {
    use_aurora           = true
    aurora_replica_count = 1
  }
  override_data {
    target = data.aws_rds_engine_version.selected
    values = { version = "17.9", parameter_group_family = "aurora-postgresql17" }
  }

  assert {
    condition     = length(aws_db_instance.standard) == 0 && length(aws_rds_cluster.aurora) == 1
    error_message = "Aurora mode must create one cluster and no standard RDS instance."
  }
  assert {
    condition     = length(aws_rds_cluster_instance.aurora_writer) == 1 && length(aws_rds_cluster_instance.aurora_readers) == 1
    error_message = "Aurora must have a writer and requested reader."
  }
  assert {
    condition     = length(aws_rds_cluster_parameter_group.aurora) == 1 && aws_db_parameter_group.instance.family == "aurora-postgresql17"
    error_message = "Aurora needs compatible cluster and instance parameter groups."
  }
}

run "mysql_rds" {
  command = plan
  variables { engine = "mysql" }
  override_data {
    target = data.aws_rds_engine_version.selected
    values = { version = "8.4.13", parameter_group_family = "mysql8.4" }
  }
  assert {
    condition     = aws_db_instance.standard[0].port == 3306 && aws_vpc_security_group_ingress_rule.cidr["10.0.0.0/16"].from_port == 3306
    error_message = "MySQL port and ingress must be 3306."
  }
  assert {
    condition     = contains([for p in aws_db_parameter_group.instance.parameter : p.name], "slow_query_log") && !contains([for p in aws_db_parameter_group.instance.parameter : p.name], "work_mem")
    error_message = "MySQL requires its own parameter set."
  }
}

run "mysql_aurora" {
  command = plan
  variables {
    use_aurora     = true
    engine_cluster = "aurora-mysql"
  }
  override_data {
    target = data.aws_rds_engine_version.selected
    values = { version = "8.0.mysql_aurora.3.10.3", parameter_group_family = "aurora-mysql8.0" }
  }
  assert {
    condition     = aws_rds_cluster.aurora[0].port == 3306 && aws_db_parameter_group.instance.family == "aurora-mysql8.0" && length(aws_rds_cluster_instance.aurora_readers) == 0
    error_message = "Aurora MySQL must select the correct port, family and default reader count."
  }
}
