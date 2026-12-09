# =============================================================
# Azure Firewall
# Central egress point for AKS + infra subnets (via UDR)
# Rules live in policy.tf
# =============================================================

resource "azurerm_public_ip" "fw_public_ip" {
  name                = var.fw_public_ip_name
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  ip_version          = "IPv4"
  sku                 = "Standard"
  zones               = var.fw_zones

  tags = var.tags
}

resource "azurerm_firewall" "fw" {
  name                = var.fw_name
  location            = var.location
  resource_group_name = var.resource_group_name
  sku_name            = "AZFW_VNet"
  sku_tier            = var.fw_sku_tier
  zones               = var.fw_zones

  firewall_policy_id = azurerm_firewall_policy.fw_policy.id

  ip_configuration {
    name                 = "configuration"
    subnet_id            = var.firewall_subnet_id
    public_ip_address_id = azurerm_public_ip.fw_public_ip.id
  }

  tags = var.tags
}
