variable "bucket_name" {
  description = "Назва S3-бакета для стейту."
  type        = string
}

variable "table_name" {
  description = "Назва таблиці DynamoDB для блокування."
  type        = string
}
