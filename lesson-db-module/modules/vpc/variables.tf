variable "vpc_cidr_block" {
  description = "IPv4-діапазон VPC."
  type        = string
}

variable "public_subnets" {
  description = "Три CIDR публічних підмереж у порядку зон доступності."
  type        = list(string)

  validation {
    condition     = length(var.public_subnets) == 3 && alltrue([for cidr in var.public_subnets : can(cidrnetmask(cidr))]) && length(distinct(var.public_subnets)) == 3
    error_message = "Задай три різні IPv4 CIDR для публічних підмереж."
  }
}

variable "private_subnets" {
  description = "Три CIDR приватних підмереж у порядку зон доступності."
  type        = list(string)

  validation {
    condition     = length(var.private_subnets) == 3 && alltrue([for cidr in var.private_subnets : can(cidrnetmask(cidr))]) && length(distinct(var.private_subnets)) == 3
    error_message = "Задай три різні IPv4 CIDR для приватних підмереж."
  }
}

variable "availability_zones" {
  description = "Три зони доступності, по одній на пару підмереж."
  type        = list(string)

  validation {
    condition     = length(var.availability_zones) == 3 && length(distinct(var.availability_zones)) == 3
    error_message = "Задай три різні зони доступності."
  }
}

variable "vpc_name" {
  description = "Назва VPC та префікс імен її ресурсів."
  type        = string
}

variable "enable_nat_gateway" {
  description = "Створити NAT Gateway для застосунків із приватними підмережами."
  type        = bool
  default     = true
}
