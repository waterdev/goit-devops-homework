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
    tags = { Project = "goit-devops-lesson-8-9" }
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
  count  = var.existing_network == null ? 1 : 0
  source = "./modules/vpc"

  # Recreate the lesson-5 topology after that lab's cleanup.
  vpc_cidr_block     = "10.0.0.0/16"
  public_subnets     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  private_subnets    = ["10.0.4.0/24", "10.0.5.0/24", "10.0.6.0/24"]
  availability_zones = slice(sort(data.aws_availability_zones.available.names), 0, 3)
  vpc_name           = "lesson-8-9-vpc"
}

locals {
  vpc_id             = var.existing_network == null ? module.vpc[0].vpc_id : var.existing_network.vpc_id
  public_subnet_ids  = var.existing_network == null ? module.vpc[0].public_subnet_ids : var.existing_network.public_subnet_ids
  private_subnet_ids = var.existing_network == null ? module.vpc[0].private_subnet_ids : var.existing_network.private_subnet_ids
}

module "ecr" {
  source = "./modules/ecr"

  ecr_name     = "lesson-8-9-django"
  scan_on_push = true
}

module "eks" {
  source = "./modules/eks"

  cluster_name       = "goit-lesson-8-9"
  kubernetes_version = var.kubernetes_version
  private_subnet_ids = local.private_subnet_ids
  api_client_cidrs   = var.api_client_cidrs

  # The managed node group needs private routes to reach ECR and the EKS API.
  depends_on = [module.vpc]
}
