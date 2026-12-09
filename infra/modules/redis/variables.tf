variable "resource_group_name" {}
variable "location" {}

variable "infra_subnet_id" {}
variable "vnet_id" {}

variable "environment" {
  type = string
}

################################

variable "redis_name" {
  type = string
}

variable "redis_sku" {
  type = string
}


variable "redis_endpoint_name" {
  type = string
}

variable "tags" {
  type = map(string)
}