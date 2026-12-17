# =============================================================
# Input variables - values are set in terraform.tfvars
# =============================================================

# Environment Variable
variable "environment" {
  description = "Deployment environment"
  type        = string
}

# Azure subscription to deploy into
variable "subscription_id" {
  type = string
}

#####################################

# Resource Group Infra
variable "resource_group_name" {
  type = string
}
variable "resource_group_location" {
  type = string
}

#####################################

# Virtual Network
variable "virtual_network_name" {
  type = string
}
variable "virtual_network_address" {
  type = string
}

#####################################

# infrastructure Subnet
variable "infra_subnet_name" {
  type = string
}
variable "infra_subnet_address" {
  type = string
}
# AKS Cluster Subnet
variable "aks_subnet_name" {
  type = string
}
variable "aks_subnet_address" {
  type = string
}

# MySQL Subnet
variable "mysql_subnet_name" {
  type = string
}
variable "mysql_subnet_address" {
  type = string
}

# VPN Subnet
variable "vpn_subnet_name" {
  type = string
}
variable "vpn_subnet_address" {
  type = string
}

# Firewall Subnet
variable "firewall_subnet_name" {
  type = string
}
variable "firewall_subnet_address" {
  type = string
}

# Application Gateway Subnet
variable "appgw_subnet_name" {
  type = string
}
variable "appgw_subnet_address" {
  type = string
}

# Network security group
variable "infra_nsg_name" {
  type = string
}
variable "aks_nsg_name" {
  type = string
}
variable "mysql_nsg_name" {
  type = string
}

# Route Tables
variable "aks_route_table_name" {
  type = string
}
variable "infra_route_table_name" {
  type = string
}

###########################################

# Azure container registry
variable "acr_name" {
  type = string
}

variable "acr_sku" {
  type = string
}

variable "acr_endpoint_name" {
  type = string
}

#####################################

# MySQL Flexible Server
variable "enable_mysql" {
  description = "Create the Azure MySQL Flexible Server (optional - the apps use the in-cluster MySQL)"
  type        = bool
  default     = true
}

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
}

#####################################

# Key Vault
variable "key_vault_name" {
  type = string
}
variable "key_vault_sku" {
  type = string
}
variable "key_vault_soft_delete_retention_days" {
  type = number
}
variable "key_vault_endpoint_name" {
  type = string
}
variable "key_vault_allowed_ips" {
  description = "Public IPs (CIDR) allowed through the Key Vault firewall - the machine running Terraform when it is outside the VNet. Empty = private only"
  type        = list(string)
  default     = []
}

#####################################

# GitHub Actions runner VM
variable "runner_vm_name" {
  type = string
}

variable "runner_vm_size" {
  type = string
}

variable "runner_vm_admin_username" {
  type = string
}

variable "runner_vm_os_disk_type" {
  type = string
}

variable "runner_vm_os_disk_size_gb" {
  type = number
}

variable "runner_vm_private_ip" {
  type = string
}

########################################

# Firewall variables
variable "ssh_allowed_ips" {
  description = "Public IPs allowed to SSH to the runner VM through the firewall (DNAT)"
  type        = list(string)
}

variable "fw_public_ip_name" {
  type = string
}

variable "fw_name" {
  type = string
}

variable "fw_policy_name" {
  type = string
}

variable "fw_sku_tier" {
  type = string
}

#####################################

variable "aks_version" {
  type = string
}

variable "aks_name" {
  type = string
}

variable "aks_resources_rg" {
  type = string
}

variable "aks_sku" {
  type = string
}

# Agent Pool
variable "agent_pool_name" {
  type = string
}

variable "agent_pool_node_count" {
  type = number
}

variable "agent_pool_node_min_count" {
  type = number
}

variable "agent_pool_node_max_count" {
  type = number
}

variable "agent_pool_pods_node" {
  type = number
}

variable "agent_pool_os_sku" {
  type = string
}

variable "agent_pool_os_disk_type" {
  type = string
}

variable "agent_pool_os_disk_size" {
  type = number
}

variable "agent_pool_vm_size" {
  type = string
}


# User Pool
variable "user_pool_name" {
  type = string
}

variable "user_pool_vm_size" {
  type = string
}

variable "user_pool_node_count" {
  type = number
}

variable "user_pool_node_min_count" {
  type = number
}

variable "user_pool_node_max_count" {
  type = number
}

variable "user_pool_pods_node" {
  type = number
}

variable "user_pool_os_sku" {
  type = string
}

variable "user_pool_os_disk_type" {
  type = string
}

variable "user_pool_os_disk_size" {
  type = number
}

##########################################

variable "appgw_dns_label" {
  description = "Free Azure DNS name for the App Gateway: <label>.<region>.cloudapp.azure.com"
  type        = string
  default     = null
}

variable "appgw_name" {
  type = string
}

variable "appgw_ip_name" {
  type = string
}

variable "waf_policy_name" {
  type = string
}

variable "appgw_sku" {
  type = string
}

variable "appgw_min_capacity" {
  type = number
}

variable "appgw_max_capacity" {
  type = number
}

variable "waf_mode" {
  type = string
}

##########################################

variable "redis_name" {
  type = string
}

variable "redis_sku" {
  type = string
}

variable "redis_endpoint_name" {
  type = string
}

##########################################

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

##########################################

variable "log_analytics_name" {
  type = string
}

variable "app_insights_name" {
  type = string
}

##########################################

variable "dns_zone_name" {
  type = string
}
