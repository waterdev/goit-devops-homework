terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0, < 7.0"
    }
  }
}

locals {
  engine          = var.use_aurora ? var.engine_cluster : var.engine
  engine_version  = var.use_aurora ? var.engine_version_cluster : var.engine_version
  family_override = var.use_aurora ? var.parameter_group_family_aurora : var.parameter_group_family_rds
  postgres        = contains(["postgres", "aurora-postgresql"], local.engine)
  port            = local.postgres ? 5432 : 3306
  instance_class  = coalesce(var.instance_class, var.use_aurora ? "db.t4g.medium" : "db.t4g.micro")
  parameters = var.parameters != null ? var.parameters : (
    local.postgres ? tomap({ max_connections = "100", log_statement = "none", work_mem = "4096" }) :
    tomap({ max_connections = "100", slow_query_log = "1" })
  )
  final_snapshot = var.skip_final_snapshot ? null : coalesce(var.final_snapshot_identifier, "${var.name}-final")
}

data "aws_rds_engine_version" "selected" {
  engine       = local.engine
  version      = local.engine_version
  default_only = local.engine_version == null
}

resource "aws_db_subnet_group" "default" {
  name       = "${var.name}-subnets"
  subnet_ids = var.publicly_accessible ? var.subnet_public_ids : var.subnet_private_ids
  tags       = var.tags

  lifecycle {
    precondition {
      condition     = !var.publicly_accessible || length(distinct(var.subnet_public_ids)) >= 2
      error_message = "Для публічного режиму потрібні підмережі щонайменше у двох AZ."
    }
  }
}

resource "aws_security_group" "rds" {
  name        = "${var.name}-sg"
  description = "Database access"
  vpc_id      = var.vpc_id
  tags        = var.tags
}

resource "aws_vpc_security_group_ingress_rule" "cidr" {
  for_each          = var.allowed_cidrs
  security_group_id = aws_security_group.rds.id
  cidr_ipv4         = each.value
  ip_protocol       = "tcp"
  from_port         = local.port
  to_port           = local.port
}

resource "aws_vpc_security_group_ingress_rule" "application" {
  count                        = length(var.allowed_security_group_ids)
  security_group_id            = aws_security_group.rds.id
  referenced_security_group_id = var.allowed_security_group_ids[count.index]
  ip_protocol                  = "tcp"
  from_port                    = local.port
  to_port                      = local.port
}

resource "aws_db_parameter_group" "instance" {
  name_prefix = "${var.name}-instance-"
  family      = coalesce(local.family_override, data.aws_rds_engine_version.selected.parameter_group_family)
  description = "Instance parameters for ${var.name}"
  dynamic "parameter" {
    for_each = local.parameters
    content {
      name         = parameter.key
      value        = parameter.value
      apply_method = "pending-reboot"
    }
  }
  tags = var.tags
  lifecycle {
    create_before_destroy = true
    precondition {
      condition     = local.family_override == null || local.family_override == data.aws_rds_engine_version.selected.parameter_group_family
      error_message = "Parameter group family має відповідати engine_version."
    }
  }
}
