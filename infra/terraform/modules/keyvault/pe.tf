# =============================================================
# Key Vault Private Endpoint + Private DNS
# <kv-name>.vault.azure.net resolves to a private IP inside the VNet
# =============================================================

resource "azurerm_private_dns_zone" "kv_private_dns_zone" {
  name                = "privatelink.vaultcore.azure.net"
  resource_group_name = var.resource_group_name

  tags = var.tags
}

# Link the zone to the VNet so resources inside can resolve it
resource "azurerm_private_dns_zone_virtual_network_link" "kv_private_dns_zone_virtual_network_link" {
  name                = "vnetlink-kv"
  private_dns_zone_id = azurerm_private_dns_zone.kv_private_dns_zone.id
  virtual_network_id  = var.vnet_id

  tags = var.tags
}

# Private endpoint in the infra subnet
resource "azurerm_private_endpoint" "kv_private_endpoint" {
  name                          = var.key_vault_endpoint_name
  custom_network_interface_name = "nic-${var.key_vault_endpoint_name}" # instead of the random "<pe>.nic.<guid>"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  subnet_id                     = var.infra_subnet_id

  private_service_connection {
    is_manual_connection           = false
    name                           = "psc-${var.key_vault_endpoint_name}"
    private_connection_resource_id = azurerm_key_vault.kv.id
    subresource_names              = ["vault"]
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [azurerm_private_dns_zone.kv_private_dns_zone.id]
  }

  tags = var.tags
}
