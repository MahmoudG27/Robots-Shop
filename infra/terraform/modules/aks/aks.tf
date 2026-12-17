# =============================================================
# AKS Cluster (private)
# - API server reachable only from inside the VNet (runner VM / VPN)
# - Azure CNI + Azure network policy
# - All egress forced through the Azure Firewall (userDefinedRouting)
# - Ingress through App Gateway WAF via the AGIC add-on (see agic.tf)
# System pool is defined here, user pool in userpool.tf
# =============================================================

resource "azurerm_kubernetes_cluster" "aks" {
  name                = var.aks_name
  location            = var.location
  resource_group_name = var.resource_group_name
  dns_prefix          = "robotshop-${var.environment}"

  azure_policy_enabled              = true
  http_application_routing_enabled  = false
  local_account_disabled            = false
  support_plan                      = "KubernetesOfficial"
  kubernetes_version                = var.aks_version
  node_resource_group               = var.aks_resources_rg
  private_cluster_enabled           = true
  private_dns_zone_id               = "System" # AKS creates and manages the private DNS zone
  role_based_access_control_enabled = true
  sku_tier                          = var.aks_sku

  # Required block in azurerm 5.x. "Manual" = classic node pools + cluster autoscaler
  # (no Node Auto Provisioning / Karpenter)
  node_provisioning_profile {
    mode = "Manual"
  }

  # ---------- System node pool (critical add-ons only) ----------
  default_node_pool {
    name                         = var.agent_pool_name
    vm_size                      = var.agent_pool_vm_size
    type                         = "VirtualMachineScaleSets"
    zones                        = [1, 2, 3]
    vnet_subnet_id               = var.aks_subnet_id
    only_critical_addons_enabled = true # taint: no app pods on the system pool

    # Autoscaling
    auto_scaling_enabled = true
    node_count           = var.agent_pool_node_count
    min_count            = var.agent_pool_node_min_count
    max_count            = var.agent_pool_node_max_count
    max_pods             = var.agent_pool_pods_node
    scale_down_mode      = "Delete"

    # Disks (Ephemeral needs a VM size with a temp disk, e.g. *ads_v5)
    os_disk_size_gb   = var.agent_pool_os_disk_size
    os_disk_type      = var.agent_pool_os_disk_type
    os_sku            = var.agent_pool_os_sku
    kubelet_disk_type = "OS"
    ultra_ssd_enabled = false
    fips_enabled      = false

    # AKS defaults, declared so every plan does not show them as drift
    upgrade_settings {
      max_surge                     = "10%"
      drain_timeout_in_minutes      = 0
      node_soak_duration_in_minutes = 0
    }
  }

  # ---------- Networking ----------
  # service_cidr must not overlap with the VNet or any peered/VPN range
  network_profile {
    network_plugin    = "azure"
    network_policy    = "azure"
    outbound_type     = "userDefinedRouting" # 0.0.0.0/0 -> Firewall (route table)
    load_balancer_sku = "standard"
    ip_versions       = ["IPv4"]
    service_cidr      = "10.0.0.0/16"
    service_cidrs     = ["10.0.0.0/16"]
    dns_service_ip    = "10.0.0.10"
  }

  # ---------- Add-ons ----------
  # Container Insights -> Log Analytics
  oms_agent {
    log_analytics_workspace_id      = var.log_analytics_workspace_id
    msi_auth_for_monitoring_enabled = true
  }

  # AGIC: turns Kubernetes Ingress objects into App Gateway config
  ingress_application_gateway {
    gateway_id = var.appgw_id
  }

  # Secrets Store CSI driver: pods mount Key Vault secrets (e.g. the MySQL
  # password) via SecretProviderClass. Its identity gets "Key Vault Secrets
  # User" in the keyvault module.
  key_vault_secrets_provider {
    secret_rotation_enabled  = true
    secret_rotation_interval = "2m"
  }

  # ---------- Identities (identity.tf) ----------
  # Kubelet identity: used by nodes to pull from ACR
  kubelet_identity {
    client_id                 = azurerm_user_assigned_identity.aks_kubelet.client_id
    object_id                 = azurerm_user_assigned_identity.aks_kubelet.principal_id
    user_assigned_identity_id = azurerm_user_assigned_identity.aks_kubelet.id
  }

  # Control plane identity: manages subnet, route table, load balancers
  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.aks_control_plane.id]
  }

  # Permissions must exist before the cluster is created
  depends_on = [
    azurerm_role_assignment.cp_mi_operator,
    azurerm_role_assignment.cp_subnet,
    azurerm_role_assignment.cp_route_table,
  ]

  tags = var.tags
}
