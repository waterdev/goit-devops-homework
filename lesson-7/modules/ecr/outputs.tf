output "repository_url" {
  description = "URL приватного ECR-репозиторію для Docker."
  value       = aws_ecr_repository.this.repository_url
}
