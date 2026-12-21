terraform {
  required_version = "~> 1.14.0"
  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.17"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.38"
    }
  }
  backend "s3" {
    key     = "lesson-8-9/platform.tfstate"
    encrypt = true
  }
}
variable "kubeconfig_path" { type = string }
variable "ecr_repository" { type = string }
variable "aws_region" {
  type    = string
  default = "eu-north-1"
}
provider "helm" {
  kubernetes {
    config_path = var.kubeconfig_path
  }
}
provider "kubernetes" {
  config_path = var.kubeconfig_path
}
module "jenkins" {
  source         = "../modules/jenkins"
  ecr_repository = var.ecr_repository
  aws_region     = var.aws_region
}
module "argo_cd" {
  source = "../modules/argo_cd"
}
output "jenkins_url" { value = module.jenkins.url }
output "argo_cd_url" { value = module.argo_cd.url }
