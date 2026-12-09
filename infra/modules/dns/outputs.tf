# Name servers to configure at the domain registrar
output "dns_name_servers" {
  value = azurerm_dns_zone.qiwam_dns.name_servers
}
