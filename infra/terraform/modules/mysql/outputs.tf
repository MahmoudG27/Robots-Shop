output "mysql_server_id" {
  value = azurerm_mysql_flexible_server.mysql.id
}

# Private FQDN the apps connect to (resolves inside the VNet only)
output "mysql_fqdn" {
  value = azurerm_mysql_flexible_server.mysql.fqdn
}

output "mysql_admin_username" {
  value = azurerm_mysql_flexible_server.mysql.administrator_login
}

output "mysql_admin_password" {
  value       = random_password.mysql_admin_password.result
  sensitive   = true
  description = "MySQL admin password (sensitive) - also stored in Key Vault"
}
