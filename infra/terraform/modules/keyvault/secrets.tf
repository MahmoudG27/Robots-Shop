# =============================================================
# Secrets (e.g. MySQL connection details)
# Keys come from var.secrets; values are marked sensitive
# =============================================================

resource "azurerm_key_vault_secret" "secrets" {
  # Map keys are not secret - only the values are
  for_each = nonsensitive(toset(keys(var.secrets)))

  name         = each.key
  value        = var.secrets[each.key]
  key_vault_id = azurerm_key_vault.kv.id
  content_type = "text/plain"

  tags = var.tags

  depends_on = [
    time_sleep.wait_for_rbac,
    azurerm_private_endpoint.kv_private_endpoint, # Terraform inside the VNet goes through the PE
  ]
}
