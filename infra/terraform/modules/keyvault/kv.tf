# =============================================================
# Azure Key Vault
# RBAC authorization (no access policies). Reached through the
# private endpoint in pe.tf; the public endpoint is open only to
# key_vault_allowed_ips (e.g. the machine running Terraform in dev,
# where there is no VPN) and denies everything else.
# =============================================================

resource "azurerm_key_vault" "kv" {
  name                = var.key_vault_name
  resource_group_name = var.resource_group_name
  location            = var.location
  tenant_id           = var.tenant_id
  sku_name            = var.key_vault_sku

  rbac_authorization_enabled = true

  soft_delete_retention_days = var.key_vault_soft_delete_retention_days
  # Purge protection can never be turned off again - prod only
  purge_protection_enabled = var.environment == "prod"

  enabled_for_deployment          = false
  enabled_for_disk_encryption     = false
  enabled_for_template_deployment = false

  public_network_access_enabled = length(var.key_vault_allowed_ips) > 0

  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
    ip_rules       = var.key_vault_allowed_ips
  }

  tags = var.tags
}
