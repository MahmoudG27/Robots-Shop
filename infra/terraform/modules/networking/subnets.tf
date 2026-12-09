# =============================================================
# Subnets
# Names "GatewaySubnet" and "AzureFirewallSubnet" are required
# by Azure and must not be changed
# =============================================================

# Runner VM and all private endpoints (ACR, Redis, Storage, Key Vault)
resource "azurerm_subnet" "infra_subnet" {
  name                 = var.infra_subnet_name
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = [var.infra_subnet_address]
}

# AKS nodes + pods (Azure CNI gives every pod a VNet IP -> large range)
resource "azurerm_subnet" "aks_subnet" {
  name                 = var.aks_subnet_name
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = [var.aks_subnet_address]
}

# MySQL Flexible Server (VNet integration needs a delegated subnet)
resource "azurerm_subnet" "mysql_subnet" {
  name                 = var.mysql_subnet_name
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = [var.mysql_subnet_address]

  delegation {
    name = "delegation"
    service_delegation {
      name    = "Microsoft.DBforMySQL/flexibleServers"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

# VPN Gateway (name must be "GatewaySubnet")
resource "azurerm_subnet" "vpn_subnet" {
  name                 = var.vpn_subnet_name
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = [var.vpn_subnet_address]
}

# Azure Firewall (name must be "AzureFirewallSubnet", min /26)
resource "azurerm_subnet" "firewall_subnet" {
  name                 = var.firewall_subnet_name
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = [var.firewall_subnet_address]
}

# Application Gateway (dedicated subnet, no other resources allowed)
resource "azurerm_subnet" "appgw_subnet" {
  name                 = var.appgw_subnet_name
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = [var.appgw_subnet_address]
}
