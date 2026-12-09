# =============================================================
# Storage Private Endpoint (blob) + Private DNS
# =============================================================

resource "azurerm_private_dns_zone" "sa_private_dns_zone" {
  name                = "privatelink.blob.core.windows.net"
  resource_group_name = var.resource_group_name

  tags = var.tags
}

# Link the zone to the VNet so resources inside can resolve it
resource "azurerm_private_dns_zone_virtual_network_link" "sa_private_dns_zone_virtual_network_link" {
  name                = "vnetlink-blob"
  private_dns_zone_id = azurerm_private_dns_zone.sa_private_dns_zone.id
  virtual_network_id  = var.vnet_id

  tags = var.tags
}

# Private endpoint in the infra subnet
resource "azurerm_private_endpoint" "sa_private_endpoint" {
  name                          = var.storage_account_endpoint_name
  custom_network_interface_name = "nic-${var.storage_account_endpoint_name}" # instead of the random "<pe>.nic.<guid>"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  subnet_id                     = var.infra_subnet_id

  private_service_connection {
    is_manual_connection           = false
    name                           = "psc-${var.storage_account_endpoint_name}"
    private_connection_resource_id = azurerm_storage_account.sa.id
    subresource_names              = ["blob"]
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [azurerm_private_dns_zone.sa_private_dns_zone.id]
  }

  tags = var.tags
}
