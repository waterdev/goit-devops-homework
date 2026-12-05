variable "aws_account_id" {
  description = "ID навчального акаунта AWS."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "AWS account ID має містити 12 цифр."
  }
}

variable "aws_region" {
  description = "Регіон для S3-бакета та таблиці DynamoDB."
  type        = string
  default     = "us-west-2"
}

variable "bucket_name" {
  description = "Глобально унікальна назва S3-бакета для стейту."
  type        = string
}

variable "table_name" {
  description = "Назва таблиці DynamoDB для блокування."
  type        = string
  default     = "terraform-locks"
}
