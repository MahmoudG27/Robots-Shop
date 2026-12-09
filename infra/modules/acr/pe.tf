# =============================================================
# ACR Private Endpoint + Private DNS
# <acr-name>.azurecr.io resolves to a private IP inside the VNet
# =============================================================

resource "azurerm_private_dns_zone" "acr_private_dns_zone" {
  name                = "privatelink.azurecr.io"
  resource_group_name = var.resource_group_name

  tags = var.tags
}

# Link the zone to the VNet so resources inside can resolve it
resource "azurerm_private_dns_zone_virtual_network_link" "acr_private_dns_zone_virtual_network_link" {
  name                = "vnetlink-acr"
  private_dns_zone_id = azurerm_private_dns_zone.acr_private_dns_zone.id
  virtual_network_id  = var.vnet_id

  tags = var.tags
}

# Private endpoint in the infra subnet
resource "azurerm_private_endpoint" "acr_private_endpoint" {
  name                          = var.acr_endpoint_name
  custom_network_interface_name = "nic-${var.acr_endpoint_name}" # instead of the random "<pe>.nic.<guid>"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  subnet_id                     = var.infra_subnet_id

  private_service_connection {
    is_manual_connection           = false
    name                           = "psc-${var.acr_endpoint_name}"
    private_connection_resource_id = azurerm_container_registry.qiwam_acr.id
    subresource_names              = ["registry"]
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [azurerm_private_dns_zone.acr_private_dns_zone.id]
  }

  tags = var.tags
}
