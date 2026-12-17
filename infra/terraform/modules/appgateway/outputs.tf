output "appgw_id" {
  value = azurerm_application_gateway.appgw.id
}

output "appgw_public_ip" {
  description = "Public IP of the App Gateway - point the domain DNS A record here"
  value       = azurerm_public_ip.pip_appgw.ip_address
}

output "waf_policy_id" {
  value = azurerm_web_application_firewall_policy.waf_policy.id
}

output "appgw_fqdn" {
  description = "Azure DNS name of the App Gateway public IP (used for the TLS certificate)"
  value       = azurerm_public_ip.pip_appgw.fqdn
}
