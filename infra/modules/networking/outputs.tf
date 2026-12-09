# Virtual Network Outputs
output "virtual_network_name" {
  value = azurerm_virtual_network.qiwam_vnet.name
}
output "virtual_network_id" {
  value = azurerm_virtual_network.qiwam_vnet.id
}

# Infrastructure Subnet id
output "infra_subnet_id" {
  value = azurerm_subnet.infra_subnet.id
}

# AKS Cluster Subnet id
output "aks_subnet_id" {
  value = azurerm_subnet.aks_subnet.id
}

# PostgreSQL Subnet id
output "postgresql_subnet_id" {
  value = azurerm_subnet.postgresql_subnet.id
}

# VPN Subnet id
output "vpn_subnet_id" {
  value = azurerm_subnet.vpn_subnet.id
}

# Firewall Subnet id
output "firewall_subnet_id" {
  value = azurerm_subnet.firewall_subnet.id
}

# App Gateway Subnet id
output "appgw_subnet_id" {
  value = azurerm_subnet.appgw_subnet.id
}

# Route tables
output "aks_route_table_id" {
  value = azurerm_route_table.aks_route_table.id
}

output "infra_route_table_id" {
  value = azurerm_route_table.infra_route_table.id
}
