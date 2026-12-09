# =============================================================
# Azure Container Registry
# Private only - reached through the private endpoint in pe.tf
# (Premium SKU is required for private endpoints)
# =============================================================

resource "azurerm_container_registry" "qiwam_acr" {
  name                          = var.acr_name
  resource_group_name           = var.resource_group_name
  location                      = var.location
  sku                           = var.acr_sku
  admin_enabled                 = false
  public_network_access_enabled = false

  tags = var.tags
}

# AKS nodes (kubelet identity) can pull images
resource "azurerm_role_assignment" "aks_pull" {
  principal_id                     = var.aks_kubelet_identity_id
  role_definition_name             = "AcrPull"
  scope                            = azurerm_container_registry.qiwam_acr.id
  skip_service_principal_aad_check = true
}

# Runner VM (pipelines) can push images
resource "azurerm_role_assignment" "runner_push" {
  principal_id                     = var.runner_identity_id
  role_definition_name             = "AcrPush"
  scope                            = azurerm_container_registry.qiwam_acr.id
  skip_service_principal_aad_check = true
}
