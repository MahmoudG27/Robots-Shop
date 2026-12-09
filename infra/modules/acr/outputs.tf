# Azure Container Registry id
output "acr_id" {
  value = azurerm_container_registry.qiwam_acr.id
}

# Used in docker push / image references (<acr-name>.azurecr.io)
output "acr_login_server" {
  value = azurerm_container_registry.qiwam_acr.login_server
}
