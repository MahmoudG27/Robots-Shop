variable "resource_group_name" {}
variable "location" {}

variable "aks_kubelet_identity_id" {}
variable "runner_identity_id" {}
variable "infra_subnet_id" {}
variable "vnet_id" {}

variable "environment" {
  type = string
}

################################

variable "acr_name" {
  type = string
}

variable "acr_sku" {
  type = string
}

variable "acr_endpoint_name" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}