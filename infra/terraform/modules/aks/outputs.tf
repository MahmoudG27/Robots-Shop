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
# Identity of the Key Vault CSI driver add-on (granted read access in the keyvault module)
output "key_vault_secrets_provider_identity_principal_id" {
  value     = azurerm_kubernetes_cluster.aks.key_vault_secrets_provider[0].secret_identity[0].object_id
  sensitive = true
}

# Client ID used in SecretProviderClass (userAssignedIdentityID)
output "key_vault_secrets_provider_identity_client_id" {
  value = azurerm_kubernetes_cluster.aks.key_vault_secrets_provider[0].secret_identity[0].client_id
}

output "aks_name" {
  value = azurerm_kubernetes_cluster.aks.name
}

output "aks_id" {
  value = azurerm_kubernetes_cluster.aks.id
}
