# =============================================================
# Application Gateway WAF_v2
# Public entry point for the apps in AKS. Listeners, rules and pools
# are managed at runtime by AGIC from Kubernetes Ingress objects;
# Terraform only creates the gateway, WAF policy and public IP
# =============================================================

locals {
  frontend_ip_name      = "appGatewayFrontendIP"
  http_port_name        = "httpPort"
  https_port_name       = "httpsPort"
  backend_pool_name     = "defaultBackendPool"
  backend_settings_name = "defaultHttpSettings"
  http_listener_name    = "defaultHttpListener"
  routing_rule_name     = "defaultRoutingRule"
}

resource "azurerm_public_ip" "pip_appgw" {
  name                = var.appgw_ip_name
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  ip_version          = "IPv4"
  sku                 = "Standard"
  sku_tier            = "Regional"
  zones               = var.appgw_zones

  # free Azure DNS name: <label>.<region>.cloudapp.azure.com (null = none)
  domain_name_label = var.appgw_dns_label

  tags = var.tags
}

# WAF Policy
resource "azurerm_web_application_firewall_policy" "waf_policy" {
  name                = var.waf_policy_name
  resource_group_name = var.resource_group_name
  location            = var.location

  policy_settings {
    enabled                     = true
    mode                        = var.waf_mode
    request_body_check          = true
    file_upload_limit_in_mb     = var.waf_file_upload_limit_mb
    max_request_body_size_in_kb = var.waf_max_request_body_kb
  }

  managed_rules {
    # Microsoft Default Rule Set (successor of OWASP CRS)
    managed_rule_set {
      type    = "Microsoft_DefaultRuleSet"
      version = "2.1"
    }

    # Blocks known bad bots / scanners
    managed_rule_set {
      type    = "Microsoft_BotManagerRuleSet"
      version = "1.0"
    }
  }

  tags = var.tags
}

# Application Gateway
resource "azurerm_application_gateway" "appgw" {
  name                = var.appgw_name
  location            = var.location
  resource_group_name = var.resource_group_name
  zones               = var.appgw_zones
  fips_enabled        = false
  firewall_policy_id  = azurerm_web_application_firewall_policy.waf_policy.id

  sku {
    name = var.appgw_sku
    tier = var.appgw_sku
  }

  autoscale_configuration {
    min_capacity = var.appgw_min_capacity
    max_capacity = var.appgw_max_capacity
  }

  # Modern TLS policy (TLS 1.2+ only)
  ssl_policy {
    policy_type = "Predefined"
    policy_name = "AppGwSslPolicy20220101"
  }

  gateway_ip_configuration {
    name      = "appGatewayIpConfig"
    subnet_id = var.appgw_subnet
  }

  frontend_ip_configuration {
    name                 = local.frontend_ip_name
    public_ip_address_id = azurerm_public_ip.pip_appgw.id
  }

  frontend_port {
    name = local.http_port_name
    port = 80
  }

  frontend_port {
    name = local.https_port_name
    port = 443
  }

  # ---- Placeholder config (required by Azure to create the gateway) ----
  # AGIC replaces everything below as soon as Ingress resources are deployed.
  backend_address_pool {
    name = local.backend_pool_name
  }

  backend_http_settings {
    name                  = local.backend_settings_name
    port                  = 80
    protocol              = "Http"
    cookie_based_affinity = "Disabled"
    request_timeout       = 30
  }

  http_listener {
    name                           = local.http_listener_name
    frontend_ip_configuration_name = local.frontend_ip_name
    frontend_port_name             = local.http_port_name
    protocol                       = "Http"
  }

  request_routing_rule {
    name                       = local.routing_rule_name
    rule_type                  = "Basic"
    priority                   = 10010
    http_listener_name         = local.http_listener_name
    backend_address_pool_name  = local.backend_pool_name
    backend_http_settings_name = local.backend_settings_name
  }

  tags = var.tags

  # AGIC owns these blocks at runtime - stop Terraform from reverting its changes
  lifecycle {
    ignore_changes = [
      backend_address_pool,
      backend_http_settings,
      frontend_port,
      http_listener,
      probe,
      redirect_configuration,
      request_routing_rule,
      rewrite_rule_set,
      ssl_certificate,
      trusted_root_certificate,
      url_path_map,
      tags,
    ]
  }
}
