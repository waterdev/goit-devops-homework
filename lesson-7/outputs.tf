output "cluster_name" {
  description = "Назва EKS для aws eks update-kubeconfig."
  value       = module.eks.cluster_name
}

output "ecr_repository_url" {
  description = "URL приватного ECR для Docker push і Helm."
  value       = module.ecr.repository_url
}

output "vpc_id" {
  description = "VPC, у якій працює EKS."
  value       = local.vpc_id
}

output "public_subnet_ids" {
  description = "Публічні підмережі для зовнішнього LoadBalancer."
  value       = local.public_subnet_ids
}
