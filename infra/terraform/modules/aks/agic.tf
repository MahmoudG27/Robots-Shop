# =============================================================
# AGIC (Application Gateway Ingress Controller) permissions
# AKS creates the AGIC identity automatically; it needs rights to
# update the App Gateway that lives outside the node resource group
# =============================================================

locals {
  # Object (principal) ID of the identity AKS created for the AGIC add-on
  agic_principal_id = azurerm_kubernetes_cluster.aks.ingress_application_gateway[0].ingress_application_gateway_identity[0].object_id
}

# AGIC updates listeners, rules, backend pools, probes... on the App Gateway
resource "azurerm_role_assignment" "agic_appgw_contributor" {
  scope                            = var.appgw_id
  role_definition_name             = "Contributor"
  principal_id                     = local.agic_principal_id
  skip_service_principal_aad_check = true
}

# AGIC reads the resource group that contains the App Gateway
resource "azurerm_role_assignment" "agic_rg_reader" {
  scope                            = var.resource_group_id
  role_definition_name             = "Reader"
  principal_id                     = local.agic_principal_id
  skip_service_principal_aad_check = true
}

# AGIC needs to join the App Gateway subnet when it updates the gateway
resource "azurerm_role_assignment" "agic_subnet_network_contributor" {
  scope                            = var.appgw_subnet_id
  role_definition_name             = "Network Contributor"
  principal_id                     = local.agic_principal_id
  skip_service_principal_aad_check = true
}
