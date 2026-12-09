# =============================================================
# Key Vault RBAC
#   - Terraform caller -> Secrets Officer (writes the secrets below)
#   - AKS CSI driver   -> Secrets User    (pods read secrets)
# =============================================================

resource "azurerm_role_assignment" "deployer_secrets_officer" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = var.deployer_object_id
}

resource "azurerm_role_assignment" "aks_secrets_user" {
  scope                            = azurerm_key_vault.kv.id
  role_definition_name             = "Key Vault Secrets User"
  principal_id                     = var.aks_secrets_provider_identity_id
  skip_service_principal_aad_check = true
}

# New role assignments take a while to reach the Key Vault data plane;
# without this wait the first apply usually fails with 403 on the secrets
resource "time_sleep" "wait_for_rbac" {
  create_duration = "60s"

  depends_on = [azurerm_role_assignment.deployer_secrets_officer]
}
