variable "ecr_name" {
  description = "Назва приватного ECR-репозиторію."
  type        = string
}

variable "scan_on_push" {
  description = "Чи сканувати образ після завантаження в репозиторій."
  type        = bool
  default     = true
}

variable "repository_principal_arn" {
  description = "ARN AWS-акаунта, якому делеговано push і pull для цього репозиторію."
  type        = string
}
