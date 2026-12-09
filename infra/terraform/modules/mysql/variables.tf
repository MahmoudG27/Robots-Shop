variable "resource_group_name" {}
variable "location" {}

variable "mysql_subnet_id" {}
variable "vnet_id" {}

variable "environment" {
  type = string
}

################################

variable "mysql_name" {
  type = string
}

variable "mysql_admin_username" {
  type = string
}

variable "mysql_version" {
  type = string
}

variable "mysql_sku" {
  type = string
}

variable "mysql_storage_gb" {
  type = number
}

variable "mysql_ha_enabled" {
  type = bool
}

variable "mysql_backup_retention_days" {
  type = number

  validation {
    condition     = var.mysql_backup_retention_days >= 1 && var.mysql_backup_retention_days <= 35
    error_message = "mysql_backup_retention_days must be between 1 and 35."
  }
}

variable "tags" {
  type = map(string)
}
