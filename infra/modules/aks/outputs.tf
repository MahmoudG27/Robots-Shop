# AKS Cluster Identity id
output "aks_control_plane_identity_principal_id" {
  value     = azurerm_user_assigned_identity.aks_control_plane.principal_id
  sensitive = true
}

output "agic_identity_principal_id" {
  value     = local.agic_principal_id
  sensitive = true
}

output "aks_kubelet_identity_principal_id" {
  value     = azurerm_user_assigned_identity.aks_kubelet.principal_id
  sensitive = true
}
output "aks_name" {
  value = azurerm_kubernetes_cluster.aks.name
}
