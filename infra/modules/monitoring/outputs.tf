output "log_analytics_workspace_id" {
  value = azurerm_log_analytics_workspace.qiwam_log_analytics.id
}

output "app_insights_connection_string" {
  value     = azurerm_application_insights.qiwam_app_insights.connection_string
  sensitive = true
}