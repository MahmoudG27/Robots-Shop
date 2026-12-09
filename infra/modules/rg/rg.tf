# =============================================================
# Resource Group
# Holds every resource of the environment (except AKS node RG)
# =============================================================

resource "azurerm_resource_group" "qiwam_rg" {
  name     = var.resource_group_name
  location = var.resource_group_location

  tags = var.tags
}
