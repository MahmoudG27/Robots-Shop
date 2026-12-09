# =============================================================
# Public DNS Zone
# After apply: set the domain's NS records at the registrar to
# dns_name_servers, then add an A record for the App Gateway IP
# =============================================================

resource "azurerm_dns_zone" "qiwam_dns" {
  name                = var.dns_zone_name
  resource_group_name = var.resource_group_name

  tags = var.tags
}
