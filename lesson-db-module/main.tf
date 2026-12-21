terraform {
  required_version = "~> 1.14.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region              = var.aws_region
  allowed_account_ids = [var.aws_account_id]
  default_tags {
    tags = { Project = "goit-devops-lesson-db-module", Environment = "lab" }
  }
}
data "aws_availability_zones" "available" {
  state = "available"
  filter {
    name   = "zone-type"
    values = ["availability-zone"]
  }
}
module "vpc" {
  count              = var.existing_network == null ? 1 : 0
  source             = "./modules/vpc"
  vpc_cidr_block     = "10.0.0.0/16"
  public_subnets     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  private_subnets    = ["10.0.4.0/24", "10.0.5.0/24", "10.0.6.0/24"]
  availability_zones = slice(sort(data.aws_availability_zones.available.names), 0, 3)
  vpc_name           = "${var.name}-vpc"
  enable_nat_gateway = false
}
module "rds" {
  source                        = "./modules/rds"
  name                          = var.name
  vpc_id                        = var.existing_network == null ? module.vpc[0].vpc_id : var.existing_network.vpc_id
  subnet_private_ids            = var.existing_network == null ? module.vpc[0].private_subnet_ids : var.existing_network.private_subnet_ids
  subnet_public_ids             = var.existing_network == null ? module.vpc[0].public_subnet_ids : var.existing_network.public_subnet_ids
  deletion_protection           = !var.lab_cleanup
  skip_final_snapshot           = var.lab_cleanup
  use_aurora                    = var.use_aurora
  engine                        = var.engine
  engine_cluster                = var.engine_cluster
  engine_version                = var.engine_version
  engine_version_cluster        = var.engine_version_cluster
  instance_class                = var.instance_class
  allocated_storage             = var.allocated_storage
  db_name                       = var.db_name
  username                      = var.username
  publicly_accessible           = var.publicly_accessible
  allowed_cidrs                 = var.allowed_cidrs
  allowed_security_group_ids    = var.allowed_security_group_ids
  multi_az                      = var.multi_az
  aurora_replica_count          = var.aurora_replica_count
  backup_retention_period       = var.backup_retention_period
  parameters                    = var.parameters
  cluster_parameters            = var.cluster_parameters
  parameter_group_family_rds    = var.parameter_group_family_rds
  parameter_group_family_aurora = var.parameter_group_family_aurora
  final_snapshot_identifier     = var.final_snapshot_identifier
  tags                          = { Name = var.name }
}
