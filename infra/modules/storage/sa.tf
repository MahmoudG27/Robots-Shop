# =============================================================
# Storage Account (Blob)
# Private only, Entra ID auth only (no access keys),
# versioning + 30 days soft delete
# =============================================================

resource "azurerm_storage_account" "sa" {
  name                = var.storage_account_name
  resource_group_name = var.resource_group_name
  location            = var.location

  public_network_access = "Disabled"

  account_kind             = "StorageV2"
  account_tier             = var.storage_account_tier
  account_replication_type = var.storage_account_replication_type
  access_tier              = "Hot"

  # Network Security
  allow_nested_items_to_be_public = false
  https_traffic_only_enabled      = true
  min_tls_version                 = "TLS1_2"

  # Authentication
  shared_access_key_enabled       = false
  default_to_oauth_authentication = true

  # Encryption
  infrastructure_encryption_enabled = true

  # Data Protection
  blob_properties {
    versioning_enabled  = true
    change_feed_enabled = true

    delete_retention_policy {
      days = 30
    }

    container_delete_retention_policy {
      days = 30
    }
  }

  tags = var.tags
}
