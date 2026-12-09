variable "resource_group_name" {}
variable "location" {}

variable "infra_subnet_id" {}
variable "vnet_id" {}

variable "tenant_id" {}
variable "deployer_object_id" {}               # identity running Terraform (writes secrets)
variable "aks_secrets_provider_identity_id" {} # AKS CSI driver identity (reads secrets)

variable "environment" {
  type = string
}

################################

variable "key_vault_name" {
  type = string
}

variable "key_vault_sku" {
  type = string
}

variable "key_vault_soft_delete_retention_days" {
  type = number

  validation {
    condition     = var.key_vault_soft_delete_retention_days >= 7 && var.key_vault_soft_delete_retention_days <= 90
    error_message = "key_vault_soft_delete_retention_days must be between 7 and 90."
  }
}

variable "key_vault_endpoint_name" {
  type = string
}

# Public IPs (CIDR) allowed through the Key Vault firewall. Empty = private only
variable "key_vault_allowed_ips" {
  type    = list(string)
  default = []
}

# name => value
variable "secrets" {
  type      = map(string)
  sensitive = true
  default   = {}
}

variable "tags" {
  type = map(string)
}
