# =============================================================
# AKS User Node Pool
# Runs the application workloads (fixed size, no autoscaling)
# Pods needing persistent data should use PVCs (Azure Disk/Files CSI)
# =============================================================

resource "azurerm_kubernetes_cluster_node_pool" "userpool" {
  name                  = var.user_pool_name
  kubernetes_cluster_id = azurerm_kubernetes_cluster.aks.id
  mode                  = "User"
  vm_size               = var.user_pool_vm_size
  zones                 = ["1", "2", "3"]
  vnet_subnet_id        = var.aks_subnet_id

  node_count = var.user_pool_node_count
  max_pods   = var.user_pool_pods_node

  os_disk_size_gb   = var.user_pool_os_disk_size
  os_disk_type      = var.user_pool_os_disk_type
  os_sku            = var.user_pool_os_sku
  kubelet_disk_type = "OS"

  tags = var.tags
}
