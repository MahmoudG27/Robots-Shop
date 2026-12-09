# =============================================================
# Network Security Groups
# Default Azure rules only (VNet-to-VNet allowed, Internet inbound denied)
# Add custom rules here when needed
# =============================================================

# ---------- Infra subnet ----------
resource "azurerm_network_security_group" "infra_nsg" {
  name                = var.infra_nsg_name
  resource_group_name = var.resource_group_name
  location            = var.location

  tags = var.tags
}

resource "azurerm_subnet_network_security_group_association" "infra_association" {
  network_security_group_id = azurerm_network_security_group.infra_nsg.id
  subnet_id                 = azurerm_subnet.infra_subnet.id
}

# ---------- AKS subnet ----------
resource "azurerm_network_security_group" "aks_nsg" {
  name                = var.aks_nsg_name
  resource_group_name = var.resource_group_name
  location            = var.location

  tags = var.tags
}

resource "azurerm_subnet_network_security_group_association" "aks_association" {
  network_security_group_id = azurerm_network_security_group.aks_nsg.id
  subnet_id                 = azurerm_subnet.aks_subnet.id
}

# ---------- PostgreSQL subnet ----------
resource "azurerm_network_security_group" "postgresql_nsg" {
  name                = var.postgresql_nsg_name
  resource_group_name = var.resource_group_name
  location            = var.location

  tags = var.tags
}

resource "azurerm_subnet_network_security_group_association" "postgresql_association" {
  network_security_group_id = azurerm_network_security_group.postgresql_nsg.id
  subnet_id                 = azurerm_subnet.postgresql_subnet.id
}
