variable "aws_account_id" {
  description = "ID особистого навчального акаунта AWS."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "AWS account ID має містити 12 цифр."
  }
}

variable "aws_region" {
  description = "Регіон навчальної інфраструктури."
  type        = string
  default     = "eu-north-1"
}

variable "kubernetes_version" {
  description = "Версія Kubernetes, яка ще підтримується EKS у стандартному режимі."
  type        = string
  default     = "1.35"
}

variable "api_client_cidrs" {
  description = "Публічні IPv4 CIDR, яким дозволено доступ до EKS API, наприклад IP робочої станції з /32."
  type        = list(string)

  validation {
    condition = length(var.api_client_cidrs) > 0 && alltrue([
      for cidr in var.api_client_cidrs : can(cidrnetmask(cidr)) && cidr != "0.0.0.0/0"
    ])
    error_message = "Вкажіть один чи більше конкретних IPv4 CIDR для EKS API."
  }
}

variable "existing_network" {
  description = "VPC і підмережі з живого ДЗ5. За замовчуванням Terraform відтворює мережу із цього завдання."
  type = object({
    vpc_id             = string
    public_subnet_ids  = list(string)
    private_subnet_ids = list(string)
  })
  default = null

  validation {
    condition = var.existing_network == null ? true : (
      length(distinct(var.existing_network.public_subnet_ids)) >= 2 &&
      length(distinct(var.existing_network.private_subnet_ids)) >= 2
    )
    error_message = "Вкажіть щонайменше по дві публічні й приватні підмережі у різних зонах."
  }
}
