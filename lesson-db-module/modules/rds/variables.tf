variable "name" {
  description = "Унікальний префікс ідентифікаторів БД і мережевих ресурсів."
  type        = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,39}$", var.name)) && !endswith(var.name, "-") && !strcontains(var.name, "--")
    error_message = "Назва має починатися з малої літери, містити до 40 символів та коректні дефіси."
  }
}

variable "use_aurora" {
  description = "true створює кластер Aurora, false — окремий RDS instance."
  type        = bool
  default     = false
}

variable "engine" {
  description = "Двигун RDS: postgres або mysql."
  type        = string
  default     = "postgres"
  validation {
    condition     = contains(["postgres", "mysql"], var.engine)
    error_message = "Некоректне значення engine."
  }
}

variable "engine_cluster" {
  description = "Двигун Aurora: aurora-postgresql або aurora-mysql."
  type        = string
  default     = "aurora-postgresql"
  validation {
    condition     = contains(["aurora-postgresql", "aurora-mysql"], var.engine_cluster)
    error_message = "Некоректне значення engine_cluster."
  }
}

variable "engine_version" {
  description = "Версія RDS; null вибирає версію за замовчуванням регіону."
  type        = string
  default     = null
}

variable "engine_version_cluster" {
  description = "Версія Aurora; null вибирає версію за замовчуванням регіону."
  type        = string
  default     = null
}

variable "instance_class" {
  description = "Клас інстансу; null вибирає db.t4g.micro для RDS або db.t4g.medium для Aurora."
  type        = string
  default     = null
}

variable "allocated_storage" {
  description = "Сховище RDS у GiB; Aurora масштабує сховище автоматично."
  type        = number
  default     = 20
  validation {
    condition     = var.allocated_storage >= 20
    error_message = "Некоректне значення allocated_storage."
  }
}

variable "db_name" {
  description = "Назва початкової бази даних."
  type        = string
  default     = "myapp"
}

variable "username" {
  description = "Ім’я адміністратора; пароль створює AWS Secrets Manager."
  type        = string
  default     = "dbadmin"
}

variable "vpc_id" {
  description = "VPC для Security Group."
  type        = string
}

variable "subnet_private_ids" {
  description = "Приватні підмережі у щонайменше двох AZ."
  type        = list(string)
  validation {
    condition     = length(distinct(var.subnet_private_ids)) >= 2
    error_message = "Некоректне значення subnet_private_ids."
  }
}

variable "subnet_public_ids" {
  description = "Публічні підмережі лише для явно дозволеного публічного режиму."
  type        = list(string)
  default     = []
}

variable "publicly_accessible" {
  description = "Дозволяє RDS/Aurora мати публічну адресу."
  type        = bool
  default     = false
}

variable "allowed_cidrs" {
  description = "IPv4 CIDR клієнтів БД; відкриття 0.0.0.0/0 заборонено."
  type        = set(string)
  default     = []
  validation {
    condition     = alltrue([for cidr in var.allowed_cidrs : can(cidrnetmask(cidr)) && !endswith(cidr, "/0")])
    error_message = "Некоректне значення allowed_cidrs."
  }
}

variable "allowed_security_group_ids" {
  description = "Security Group дозволених застосунків."
  type        = list(string)
  default     = []
}

variable "multi_az" {
  description = "Для RDS створює standby в іншій AZ; Aurora використовує свої репліки."
  type        = bool
  default     = false
}

variable "aurora_replica_count" {
  description = "Кількість reader-інстансів Aurora понад writer, від 0 до 15."
  type        = number
  default     = 0
  validation {
    condition     = var.aurora_replica_count >= 0 && var.aurora_replica_count <= 15 && floor(var.aurora_replica_count) == var.aurora_replica_count
    error_message = "Некоректне значення aurora_replica_count."
  }
}

variable "backup_retention_period" {
  description = "Період зберігання автоматичних резервних копій (1–35 днів)."
  type        = number
  default     = 7
  validation {
    condition     = var.backup_retention_period >= 1 && var.backup_retention_period <= 35 && floor(var.backup_retention_period) == var.backup_retention_period
    error_message = "Некоректне значення backup_retention_period."
  }
}

variable "parameters" {
  description = "Параметри інстансу; null використовує engine-specific defaults."
  type        = map(string)
  default     = null
}

variable "cluster_parameters" {
  description = "Додаткові параметри на рівні Aurora cluster."
  type        = map(string)
  default     = {}
}

variable "parameter_group_family_rds" {
  description = "Родина RDS parameter group; null визначається за версією."
  type        = string
  default     = null
}

variable "parameter_group_family_aurora" {
  description = "Родина Aurora parameter group; null визначається за версією."
  type        = string
  default     = null
}

variable "deletion_protection" {
  description = "Захист БД від випадкового видалення."
  type        = bool
  default     = true
}

variable "skip_final_snapshot" {
  description = "Пропустити фінальний snapshot при видаленні; лише для тимчасового тесту."
  type        = bool
  default     = false
}

variable "final_snapshot_identifier" {
  description = "Унікальне ім’я фінального snapshot; за замовчуванням name-final."
  type        = string
  default     = null
}

variable "tags" {
  description = "Теги всіх ресурсів модуля."
  type        = map(string)
  default     = {}
}
