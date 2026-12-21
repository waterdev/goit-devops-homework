variable "ecr_name" {
  description = "Назва приватного ECR-репозиторію."
  type        = string
}

variable "scan_on_push" {
  description = "Чи сканувати образ після завантаження в репозиторій."
  type        = bool
  default     = true
}
