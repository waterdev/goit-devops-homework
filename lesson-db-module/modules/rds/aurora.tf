resource "aws_rds_cluster_parameter_group" "aurora" {
  count       = var.use_aurora ? 1 : 0
  name_prefix = "${var.name}-cluster-"
  family      = coalesce(local.family_override, data.aws_rds_engine_version.selected.parameter_group_family)
  description = "Cluster parameters for ${var.name}"
  dynamic "parameter" {
    for_each = var.cluster_parameters
    content {
      name         = parameter.key
      value        = parameter.value
      apply_method = "pending-reboot"
    }
  }
  tags = var.tags
  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_rds_cluster" "aurora" {
  count = var.use_aurora ? 1 : 0

  cluster_identifier              = "${var.name}-cluster"
  engine                          = local.engine
  engine_version                  = data.aws_rds_engine_version.selected.version
  database_name                   = var.db_name
  master_username                 = var.username
  manage_master_user_password     = true
  port                            = local.port
  storage_encrypted               = true
  db_subnet_group_name            = aws_db_subnet_group.default.name
  vpc_security_group_ids          = [aws_security_group.rds.id]
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.aurora[0].name
  backup_retention_period         = var.backup_retention_period
  deletion_protection             = var.deletion_protection
  skip_final_snapshot             = var.skip_final_snapshot
  final_snapshot_identifier       = local.final_snapshot
  copy_tags_to_snapshot           = true
  tags                            = var.tags
}

resource "aws_rds_cluster_instance" "aurora_writer" {
  count                   = var.use_aurora ? 1 : 0
  identifier              = "${var.name}-writer"
  cluster_identifier      = aws_rds_cluster.aurora[0].id
  engine                  = aws_rds_cluster.aurora[0].engine
  engine_version          = aws_rds_cluster.aurora[0].engine_version
  instance_class          = local.instance_class
  db_subnet_group_name    = aws_db_subnet_group.default.name
  db_parameter_group_name = aws_db_parameter_group.instance.name
  publicly_accessible     = var.publicly_accessible
  promotion_tier          = 0
  tags                    = var.tags
}

resource "aws_rds_cluster_instance" "aurora_readers" {
  count                   = var.use_aurora ? var.aurora_replica_count : 0
  identifier              = "${var.name}-reader-${count.index + 1}"
  cluster_identifier      = aws_rds_cluster.aurora[0].id
  engine                  = aws_rds_cluster.aurora[0].engine
  engine_version          = aws_rds_cluster.aurora[0].engine_version
  instance_class          = local.instance_class
  db_subnet_group_name    = aws_db_subnet_group.default.name
  db_parameter_group_name = aws_db_parameter_group.instance.name
  publicly_accessible     = var.publicly_accessible
  promotion_tier          = 1
  tags                    = var.tags

  depends_on = [aws_rds_cluster_instance.aurora_writer]
}
