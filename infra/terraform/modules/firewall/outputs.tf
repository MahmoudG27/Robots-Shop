# Private IP - used as next hop in the route tables
output "fw_private_ip" {
  value = azurerm_firewall.fw.ip_configuration[0].private_ip_address
}

# Public IP - all egress traffic leaves with this IP (and DNAT/SSH enters on it)
output "fw_public_ip" {
  value = azurerm_public_ip.fw_public_ip.ip_address
}

output "fw_id" {
  value = azurerm_firewall.fw.id
}
