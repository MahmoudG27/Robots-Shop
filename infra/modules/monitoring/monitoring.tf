# =============================================================
# Monitoring
# Log Analytics   -> AKS Container Insights (+ diagnostic settings later)
# App Insights    -> application telemetry (workspace-based)
# =============================================================

resource "azurerm_log_analytics_workspace" "qiwam_log_analytics" {
  name                = var.log_analytics_name
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = "PerGB2018"
  retention_in_days   = 30

  tags = var.tags
}

resource "azurerm_application_insights" "qiwam_app_insights" {
  name                = var.app_insights_name
  resource_group_name = var.resource_group_name
  location            = var.location
  application_type    = "web"
  workspace_id        = azurerm_log_analytics_workspace.qiwam_log_analytics.id

  tags = var.tags
}
