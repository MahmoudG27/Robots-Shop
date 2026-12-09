# =============================================================
# GPU VM (Windows Server + NVIDIA A10)
# Optional - controlled by var.enable_gpu_vm (disabled in dev)
# =============================================================

resource "random_password" "gpu_vm_admin_password" {
  count            = var.enable_gpu_vm ? 1 : 0
  length           = 24
  lower            = true
  min_lower        = 1
  min_numeric      = 1
  min_special      = 1
  min_upper        = 1
  numeric          = true
  override_special = "_"
  special          = true
  upper            = true
}

resource "azurerm_network_interface" "gpu_vm_nic" {
  count               = var.enable_gpu_vm ? 1 : 0
  name                = "nic-${var.gpu_vm_name}"
  resource_group_name = var.resource_group_name
  location            = var.location

  ip_configuration {
    name                          = "ipconfig1"
    subnet_id                     = var.infra_subnet_id
    private_ip_address_allocation = "Static"
    private_ip_address            = var.gpu_vm_private_ip
  }

  tags = var.tags
}

resource "azurerm_windows_virtual_machine" "gpu_vm" {
  count                 = var.enable_gpu_vm ? 1 : 0
  name                  = var.gpu_vm_name
  resource_group_name   = var.resource_group_name
  location              = var.location
  size                  = var.gpu_vm_size
  admin_username        = var.gpu_vm_admin_username
  admin_password        = random_password.gpu_vm_admin_password[0].result
  computer_name         = "qiwam-${var.environment}-gpu" # Windows hostname: max 15 chars
  network_interface_ids = [azurerm_network_interface.gpu_vm_nic[0].id]

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = var.gpu_vm_os_disk_type
    disk_size_gb         = var.gpu_vm_os_disk_size_gb
  }

  source_image_reference {
    publisher = "MicrosoftWindowsServer"
    offer     = "WindowsServer"
    sku       = var.gpu_vm_image_sku
    version   = "latest"
  }

  tags = var.tags
}

# Installs the NVIDIA GRID driver required by NVads A10 v5 sizes
resource "azurerm_virtual_machine_extension" "gpu_driver" {
  count                      = var.enable_gpu_vm ? 1 : 0
  name                       = "NvidiaGpuDriverWindows"
  virtual_machine_id         = azurerm_windows_virtual_machine.gpu_vm[0].id
  publisher                  = "Microsoft.HpcCompute"
  type                       = "NvidiaGpuDriverWindows"
  type_handler_version       = "1.6"
  auto_upgrade_minor_version = true

  tags = var.tags
}
