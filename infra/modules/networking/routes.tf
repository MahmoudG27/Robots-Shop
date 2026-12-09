# =============================================================
# Route Tables (UDR)
# Force all outbound internet traffic through the Azure Firewall
# =============================================================

# ---------- AKS subnet ----------
resource "azurerm_route_table" "aks_route_table" {
  name                = var.aks_route_table_name
  resource_group_name = var.resource_group_name
  location            = var.location

  bgp_route_propagation_enabled = false

  route {
    name                   = "default"
    address_prefix         = "0.0.0.0/0"
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = var.fw_private_ip
  }

  # Return traffic to P2S VPN clients must go back through the VPN gateway,
  # otherwise it hits the 0.0.0.0/0 route and the Firewall drops it (asymmetric)
  dynamic "route" {
    for_each = var.vpn_address_pool
    content {
      name           = "vpn-clients-${index(var.vpn_address_pool, route.value)}"
      address_prefix = route.value
      next_hop_type  = "VirtualNetworkGateway"
    }
  }

  tags = var.tags
}

resource "azurerm_subnet_route_table_association" "aks_association" {
  subnet_id      = azurerm_subnet.aks_subnet.id
  route_table_id = azurerm_route_table.aks_route_table.id
}

# ---------- Infra subnet ----------
# New VNets have no default outbound access -> without this route the VMs
# can't reach apt, Docker, Azure DevOps, NVIDIA drivers...
# Private endpoint traffic is not affected (PE /32 routes win)
resource "azurerm_route_table" "infra_route_table" {
  name                = var.infra_route_table_name
  resource_group_name = var.resource_group_name
  location            = var.location

  bgp_route_propagation_enabled = false

  route {
    name                   = "default"
    address_prefix         = "0.0.0.0/0"
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = var.fw_private_ip
  }

  dynamic "route" {
    for_each = var.vpn_address_pool
    content {
      name           = "vpn-clients-${index(var.vpn_address_pool, route.value)}"
      address_prefix = route.value
      next_hop_type  = "VirtualNetworkGateway"
    }
  }

  tags = var.tags
}

resource "azurerm_subnet_route_table_association" "infra_association" {
  subnet_id      = azurerm_subnet.infra_subnet.id
  route_table_id = azurerm_route_table.infra_route_table.id
}
