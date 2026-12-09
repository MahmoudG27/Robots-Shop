# inheritance from root module
variable "resource_group_name" {}
variable "location" {}

variable "fw_private_ip" {}

variable "environment" {
  type = string
}

################################

# Virtual Network

variable "virtual_network_name" {
  type = string
}
variable "virtual_network_address" {
  type = string
}
########################################

# infrastructure Subnet like VMs, ACR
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

# Postgresql Subnet
variable "postgresql_subnet_name" {
  type = string
}
variable "postgresql_subnet_address" {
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

# Network Security Groups
variable "infra_nsg_name" {
  type = string
}
variable "aks_nsg_name" {
  type = string
}
variable "postgresql_nsg_name" {
  type = string
}

# Route tables
variable "aks_route_table_name" {
  type = string
}
variable "infra_route_table_name" {
  type = string
}

# P2S VPN client address pool (routed back through the VPN gateway)
variable "vpn_address_pool" {
  type = list(string)
}

# Tags
variable "tags" {
  type    = map(string)
  default = {}
}