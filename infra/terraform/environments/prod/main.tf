# =============================================================
# Robots-Shop - PROD environment
# Wires all modules together. Values live in terraform.tfvars
# =============================================================

# Tenant + identity running Terraform (used by the Key Vault module)
data "azurerm_client_config" "current" {}

locals {
  common_tags = {
    Environment = var.environment
    Project     = "Robots-Shop"
    ManagedBy   = "Terraform"
    Owner       = "DevOps"
  }
}

# -------------------------------------------------------------
# Foundation: Resource Group + Network + Firewall
# -------------------------------------------------------------

module "ResourceGroup" {
  source                  = "../../modules/rg"
  resource_group_name     = var.resource_group_name
  resource_group_location = var.resource_group_location

  environment = var.environment
  tags        = local.common_tags
}

module "Network" {
  source                  = "../../modules/networking"
  virtual_network_name    = var.virtual_network_name
  virtual_network_address = var.virtual_network_address
  infra_subnet_name       = var.infra_subnet_name
  infra_subnet_address    = var.infra_subnet_address
  aks_subnet_name         = var.aks_subnet_name
  aks_subnet_address      = var.aks_subnet_address
  mysql_subnet_name       = var.mysql_subnet_name
  mysql_subnet_address    = var.mysql_subnet_address
  vpn_subnet_name         = var.vpn_subnet_name
  vpn_subnet_address      = var.vpn_subnet_address
  firewall_subnet_name    = var.firewall_subnet_name
  firewall_subnet_address = var.firewall_subnet_address
  appgw_subnet_name       = var.appgw_subnet_name
  appgw_subnet_address    = var.appgw_subnet_address

  infra_nsg_name         = var.infra_nsg_name
  aks_nsg_name           = var.aks_nsg_name
  mysql_nsg_name         = var.mysql_nsg_name
  aks_route_table_name   = var.aks_route_table_name
  infra_route_table_name = var.infra_route_table_name
  vpn_address_pool       = var.vpn_address_pool # return route for VPN clients

  resource_group_name = module.ResourceGroup.resource_group_name
  location            = module.ResourceGroup.resource_group_location
  fw_private_ip       = module.Firewall.fw_private_ip # next hop for 0.0.0.0/0

  environment = var.environment
  tags        = local.common_tags
}

module "Firewall" {
  source            = "../../modules/firewall"
  fw_public_ip_name = var.fw_public_ip_name
  fw_name           = var.fw_name
  fw_policy_name    = var.fw_policy_name
  fw_sku_tier       = var.fw_sku_tier

  resource_group_name  = module.ResourceGroup.resource_group_name
  location             = module.ResourceGroup.resource_group_location
  firewall_subnet_id   = module.Network.firewall_subnet_id
  aks_subnet_address   = var.aks_subnet_address
  infra_subnet_address = var.infra_subnet_address

  # the App Gateway DNS name (built from the label, not the module output,
  # to keep the firewall independent of the gateway)
  app_fqdns = var.appgw_dns_label == null ? [] : [
    "${var.appgw_dns_label}.${lower(replace(var.resource_group_location, " ", ""))}.cloudapp.azure.com"
  ]

  environment = var.environment
  tags        = local.common_tags
}

module "VPN" {
  source             = "../../modules/vpn"
  vpn_public_ip_name = var.vpn_public_ip_name
  vpn_gateway_name   = var.vpn_gateway_name
  vpn_gateway_sku    = var.vpn_gateway_sku
  vpn_address_pool   = var.vpn_address_pool

  resource_group_name = module.ResourceGroup.resource_group_name
  location            = module.ResourceGroup.resource_group_location
  vpn_subnet_id       = module.Network.vpn_subnet_id

  environment = var.environment
  tags        = local.common_tags
}

# -------------------------------------------------------------
# Compute: AKS + App Gateway (ingress) + VMs
# -------------------------------------------------------------

module "AKS" {
  source           = "../../modules/aks"
  aks_name         = var.aks_name
  aks_version      = var.aks_version
  aks_sku          = var.aks_sku
  aks_resources_rg = var.aks_resources_rg

  agent_pool_name           = var.agent_pool_name
  agent_pool_node_count     = var.agent_pool_node_count
  agent_pool_node_min_count = var.agent_pool_node_min_count
  agent_pool_node_max_count = var.agent_pool_node_max_count
  agent_pool_pods_node      = var.agent_pool_pods_node
  agent_pool_os_sku         = var.agent_pool_os_sku
  agent_pool_os_disk_type   = var.agent_pool_os_disk_type
  agent_pool_os_disk_size   = var.agent_pool_os_disk_size
  agent_pool_vm_size        = var.agent_pool_vm_size

  user_pool_name           = var.user_pool_name
  user_pool_node_count     = var.user_pool_node_count
  user_pool_node_min_count = var.user_pool_node_min_count
  user_pool_node_max_count = var.user_pool_node_max_count
  user_pool_pods_node      = var.user_pool_pods_node
  user_pool_os_sku         = var.user_pool_os_sku
  user_pool_os_disk_type   = var.user_pool_os_disk_type
  user_pool_os_disk_size   = var.user_pool_os_disk_size
  user_pool_vm_size        = var.user_pool_vm_size

  resource_group_name        = module.ResourceGroup.resource_group_name
  resource_group_id          = module.ResourceGroup.resource_group_id
  location                   = module.ResourceGroup.resource_group_location
  aks_subnet_id              = module.Network.aks_subnet_id
  aks_route_table_id         = module.Network.aks_route_table_id
  appgw_id                   = module.AppGateway.appgw_id
  appgw_subnet_id            = module.Network.appgw_subnet_id
  log_analytics_workspace_id = module.Monitoring.log_analytics_workspace_id

  environment = var.environment
  tags        = local.common_tags

  # Egress route + firewall rules must exist before nodes boot
  depends_on = [module.Network, module.Firewall]
}

module "AppGateway" {
  source          = "../../modules/appgateway"
  appgw_dns_label = var.appgw_dns_label
  appgw_name      = var.appgw_name
  appgw_ip_name   = var.appgw_ip_name
  appgw_sku       = var.appgw_sku
  waf_policy_name = var.waf_policy_name

  appgw_min_capacity = var.appgw_min_capacity
  appgw_max_capacity = var.appgw_max_capacity
  waf_mode           = var.waf_mode

  resource_group_name = module.ResourceGroup.resource_group_name
  location            = module.ResourceGroup.resource_group_location
  appgw_subnet        = module.Network.appgw_subnet_id

  environment = var.environment
  tags        = local.common_tags
}

module "VirtualMachines" {
  source                    = "../../modules/vms"
  runner_vm_name            = var.runner_vm_name
  runner_vm_size            = var.runner_vm_size
  runner_vm_admin_username  = var.runner_vm_admin_username
  runner_vm_os_disk_type    = var.runner_vm_os_disk_type
  runner_vm_os_disk_size_gb = var.runner_vm_os_disk_size_gb
  runner_vm_private_ip      = var.runner_vm_private_ip


  resource_group_name = module.ResourceGroup.resource_group_name
  location            = module.ResourceGroup.resource_group_location
  infra_subnet_id     = module.Network.infra_subnet_id

  environment = var.environment
  tags        = local.common_tags

  # runner.sh needs internet on first boot
  depends_on = [module.Network, module.Firewall]
}

# -------------------------------------------------------------
# Data & Registry: ACR + MySQL + Key Vault + Redis + Storage
# -------------------------------------------------------------

# Runner VM can fetch the cluster credentials (az aks get-credentials --admin)
# for bootstrap/admin work from inside the VNet (private cluster).
# CI itself does not deploy: ArgoCD pulls from Git
resource "azurerm_role_assignment" "runner_aks_admin" {
  principal_id                     = module.VirtualMachines.runner_vm_identity_id
  role_definition_name             = "Azure Kubernetes Service Cluster Admin Role"
  scope                            = module.AKS.aks_id
  skip_service_principal_aad_check = true
}

module "ACR" {
  source            = "../../modules/acr"
  acr_name          = var.acr_name
  acr_sku           = var.acr_sku
  acr_endpoint_name = var.acr_endpoint_name

  resource_group_name     = module.ResourceGroup.resource_group_name
  location                = module.ResourceGroup.resource_group_location
  aks_kubelet_identity_id = module.AKS.aks_kubelet_identity_principal_id # AcrPull
  runner_identity_id      = module.VirtualMachines.runner_vm_identity_id # AcrPush
  vnet_id                 = module.Network.virtual_network_id
  infra_subnet_id         = module.Network.infra_subnet_id

  environment = var.environment
  tags        = local.common_tags
}

module "MySQL" {
  source                      = "../../modules/mysql"
  mysql_name                  = var.mysql_name
  mysql_admin_username        = var.mysql_admin_username
  mysql_version               = var.mysql_version
  mysql_sku                   = var.mysql_sku
  mysql_storage_gb            = var.mysql_storage_gb
  mysql_ha_enabled            = var.mysql_ha_enabled
  mysql_backup_retention_days = var.mysql_backup_retention_days

  resource_group_name = module.ResourceGroup.resource_group_name
  location            = module.ResourceGroup.resource_group_location
  vnet_id             = module.Network.virtual_network_id
  mysql_subnet_id     = module.Network.mysql_subnet_id

  environment = var.environment
  tags        = local.common_tags
}

module "KeyVault" {
  source                               = "../../modules/keyvault"
  key_vault_name                       = var.key_vault_name
  key_vault_sku                        = var.key_vault_sku
  key_vault_soft_delete_retention_days = var.key_vault_soft_delete_retention_days
  key_vault_endpoint_name              = var.key_vault_endpoint_name
  key_vault_allowed_ips                = var.key_vault_allowed_ips

  resource_group_name              = module.ResourceGroup.resource_group_name
  location                         = module.ResourceGroup.resource_group_location
  vnet_id                          = module.Network.virtual_network_id
  infra_subnet_id                  = module.Network.infra_subnet_id
  tenant_id                        = data.azurerm_client_config.current.tenant_id
  deployer_object_id               = data.azurerm_client_config.current.object_id                # writes the secrets
  aks_secrets_provider_identity_id = module.AKS.key_vault_secrets_provider_identity_principal_id # pods read them (CSI)

  # MySQL connection details for the services (read via SecretProviderClass)
  secrets = {
    "mysql-host"           = module.MySQL.mysql_fqdn
    "mysql-admin-username" = module.MySQL.mysql_admin_username
    "mysql-admin-password" = module.MySQL.mysql_admin_password
  }

  environment = var.environment
  tags        = local.common_tags
}

module "Redis" {
  source              = "../../modules/redis"
  redis_name          = var.redis_name
  redis_sku           = var.redis_sku
  redis_endpoint_name = var.redis_endpoint_name

  resource_group_name = module.ResourceGroup.resource_group_name
  location            = module.ResourceGroup.resource_group_location
  vnet_id             = module.Network.virtual_network_id
  infra_subnet_id     = module.Network.infra_subnet_id

  environment = var.environment
  tags        = local.common_tags
}

module "StorageAccount" {
  source                           = "../../modules/storage"
  storage_account_name             = var.storage_account_name
  storage_account_tier             = var.storage_account_tier
  storage_account_replication_type = var.storage_account_replication_type
  storage_account_endpoint_name    = var.storage_account_endpoint_name

  resource_group_name = module.ResourceGroup.resource_group_name
  location            = module.ResourceGroup.resource_group_location
  vnet_id             = module.Network.virtual_network_id
  infra_subnet_id     = module.Network.infra_subnet_id

  environment = var.environment
  tags        = local.common_tags
}

# -------------------------------------------------------------
# Observability + DNS
# -------------------------------------------------------------

module "Monitoring" {
  source             = "../../modules/monitoring"
  log_analytics_name = var.log_analytics_name
  app_insights_name  = var.app_insights_name

  resource_group_name = module.ResourceGroup.resource_group_name
  location            = module.ResourceGroup.resource_group_location

  environment = var.environment
  tags        = local.common_tags
}

module "DNS" {
  source              = "../../modules/dns"
  dns_zone_name       = var.dns_zone_name
  resource_group_name = module.ResourceGroup.resource_group_name
  location            = module.ResourceGroup.resource_group_location

  environment = var.environment
  tags        = local.common_tags
}
