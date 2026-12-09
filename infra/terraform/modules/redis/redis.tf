# =============================================================
# Azure Managed Redis
# Private only - reached through the private endpoint in pe.tf
# =============================================================

resource "azurerm_managed_redis" "redis" {
  name                = var.redis_name
  resource_group_name = var.resource_group_name
  location            = var.location
  sku_name            = var.redis_sku

  public_network_access = "Disabled"

  # Don't set geo_replication_group_name unless active geo-replication
  # is really needed - it can't be changed after creation
  default_database {}

  tags = var.tags
}
