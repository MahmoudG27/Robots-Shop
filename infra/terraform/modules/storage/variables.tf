variable "resource_group_name" {}
variable "location" {}

variable "infra_subnet_id" {}
variable "vnet_id" {}

variable "environment" {
  type = string
}

################################

variable "storage_account_name" {
  type = string
}

variable "storage_account_tier" {
  type = string
}

variable "storage_account_replication_type" {
  type = string
}

variable "storage_account_endpoint_name" {
  type = string
}

variable "tags" {
  type = map(string)
}