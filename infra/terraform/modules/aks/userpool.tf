# =============================================================
# AKS User Node Pool
# Runs the application workloads. The cluster autoscaler adds nodes when
# pods are Pending for lack of capacity and removes idle ones
# Pods needing persistent data should use PVCs (Azure Disk/Files CSI)
# =============================================================

resource "azurerm_kubernetes_cluster_node_pool" "userpool" {
  name                  = var.user_pool_name
  kubernetes_cluster_id = azurerm_kubernetes_cluster.aks.id
  mode                  = "User"
  vm_size               = var.user_pool_vm_size
  zones                 = ["1", "2", "3"]
  vnet_subnet_id        = var.aks_subnet_id

  auto_scaling_enabled = true
  node_count           = var.user_pool_node_count # initial size only
  min_count            = var.user_pool_node_min_count
  max_count            = var.user_pool_node_max_count
  max_pods             = var.user_pool_pods_node

  os_disk_size_gb   = var.user_pool_os_disk_size
  os_disk_type      = var.user_pool_os_disk_type
  os_sku            = var.user_pool_os_sku
  kubelet_disk_type = "OS"

  # AKS defaults, declared so every plan does not show them as drift
  upgrade_settings {
    max_surge                     = "10%"
    drain_timeout_in_minutes      = 0
    node_soak_duration_in_minutes = 0
  }

  tags = var.tags

  # the autoscaler owns the node count after creation
  lifecycle {
    ignore_changes = [node_count]
  }
}
