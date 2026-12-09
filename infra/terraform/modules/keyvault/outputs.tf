output "key_vault_id" {
  value = azurerm_key_vault.kv.id
}

output "key_vault_name" {
  value = azurerm_key_vault.kv.name
}

# https://<kv-name>.vault.azure.net/
output "key_vault_uri" {
  value = azurerm_key_vault.kv.vault_uri
}
