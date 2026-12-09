# =============================================================
# AKS Managed Identities + Role Assignments
# Two separate identities (least privilege):
#   - control plane -> manages network resources
#   - kubelet       -> used by nodes (AcrPull is granted in the acr module)
# =============================================================

resource "azurerm_user_assigned_identity" "aks_control_plane" {
  name                = "id-robotshop-${var.environment}-aks-controlplane"
  location            = var.location
  resource_group_name = var.resource_group_name

  tags = var.tags
}

resource "azurerm_user_assigned_identity" "aks_kubelet" {
  name                = "id-robotshop-${var.environment}-aks-kubelet"
  location            = var.location
  resource_group_name = var.resource_group_name

  tags = var.tags
}

# Control plane can assign the kubelet identity to the nodes
resource "azurerm_role_assignment" "cp_mi_operator" {
  scope                = azurerm_user_assigned_identity.aks_kubelet.id
  role_definition_name = "Managed Identity Operator"
  principal_id         = azurerm_user_assigned_identity.aks_control_plane.principal_id
}

# Control plane manages the subnet (internal LBs, node NICs)
resource "azurerm_role_assignment" "cp_subnet" {
  scope                = var.aks_subnet_id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.aks_control_plane.principal_id
}

# Required with outbound_type = userDefinedRouting
resource "azurerm_role_assignment" "cp_route_table" {
  scope                = var.aks_route_table_id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.aks_control_plane.principal_id
}
