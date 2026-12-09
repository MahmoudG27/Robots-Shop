# =============================================================
# MySQL Private DNS
# VNet-integrated servers need a zone ending in .mysql.database.azure.com
# =============================================================

resource "azurerm_private_dns_zone" "mysql_private_dns_zone" {
  name                = "${var.mysql_name}.private.mysql.database.azure.com"
  resource_group_name = var.resource_group_name

  tags = var.tags
}

# Link the zone to the VNet so resources inside can resolve the server FQDN
resource "azurerm_private_dns_zone_virtual_network_link" "mysql_private_dns_zone_virtual_network_link" {
  name                = "vnetlink-mysql"
  private_dns_zone_id = azurerm_private_dns_zone.mysql_private_dns_zone.id
  virtual_network_id  = var.vnet_id

  tags = var.tags
}
