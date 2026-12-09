# =============================================================
# Azure Database for MySQL - Flexible Server
# Private only - VNet integration through the delegated MySQL subnet
# (no public endpoint). The admin password is stored in Key Vault
# by the keyvault module.
# =============================================================

resource "random_password" "mysql_admin_password" {
  length           = 24
  lower            = true
  min_lower        = 1
  min_numeric      = 1
  min_special      = 1
  min_upper        = 1
  numeric          = true
  override_special = "_"
  special          = true
  upper            = true
}

resource "azurerm_mysql_flexible_server" "mysql" {
  name                   = var.mysql_name
  resource_group_name    = var.resource_group_name
  location               = var.location
  administrator_login    = var.mysql_admin_username
  administrator_password = random_password.mysql_admin_password.result
  sku_name               = var.mysql_sku
  version                = var.mysql_version
  zone                   = "1"

  backup_retention_days        = var.mysql_backup_retention_days
  geo_redundant_backup_enabled = false

  # VNet integration (private access)
  delegated_subnet_id = var.mysql_subnet_id
  private_dns_zone_id = azurerm_private_dns_zone.mysql_private_dns_zone.id

  storage {
    size_gb           = var.mysql_storage_gb
    auto_grow_enabled = true
  }

  # Zone-redundant standby in another zone (General Purpose / Business Critical SKUs only)
  dynamic "high_availability" {
    for_each = var.mysql_ha_enabled ? [1] : []
    content {
      mode                      = "ZoneRedundant"
      standby_availability_zone = "2"
    }
  }

  tags = var.tags

  # The DNS zone must be linked to the VNet before the server is created
  depends_on = [azurerm_private_dns_zone_virtual_network_link.mysql_private_dns_zone_virtual_network_link]

  lifecycle {
    # Azure swaps primary/standby zones after a failover - don't fight it
    ignore_changes = [zone, high_availability[0].standby_availability_zone]

    precondition {
      condition     = !var.mysql_ha_enabled || !startswith(var.mysql_sku, "B_")
      error_message = "High availability is not supported on Burstable (B_) SKUs."
    }
  }
}

# The services (ratings PDO, shipping JDBC sslMode=DISABLED) connect without
# TLS. Traffic never leaves the VNet; turn this back ON once they use TLS.
resource "azurerm_mysql_flexible_server_configuration" "require_secure_transport" {
  name                = "require_secure_transport"
  resource_group_name = var.resource_group_name
  server_name         = azurerm_mysql_flexible_server.mysql.name
  value               = "OFF"
}
