# Azure Container Registry id
output "acr_id" {
  value = azurerm_container_registry.acr.id
}

# Used in docker push / image references (<acr-name>.azurecr.io)
output "acr_login_server" {
  value = azurerm_container_registry.acr.login_server
}
