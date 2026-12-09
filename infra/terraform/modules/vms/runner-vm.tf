# =============================================================
# GitHub Actions self-hosted runner VM (Ubuntu 26.04)
# Runs the CI jobs labelled [self-hosted, linux, aks-private] inside the
# VNet -> can reach the private AKS API, ACR and other private endpoints.
# runner.sh (custom_data) installs az cli, docker, kubectl, helm and the
# GitHub Actions runner on first boot (registration is a one-time manual
# step - see the end of runner.sh).
# =============================================================

resource "random_password" "runner_vm_admin_password" {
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

# Private NIC only - no public IP (egress via firewall, SSH via DNAT/Bastion)
resource "azurerm_network_interface" "agent_nic" {
  name                = "nic-${var.runner_vm_name}"
  resource_group_name = var.resource_group_name
  location            = var.location

  ip_configuration {
    name                          = "ipconfig1"
    subnet_id                     = var.infra_subnet_id
    private_ip_address_allocation = "Static"
    private_ip_address            = var.runner_vm_private_ip
  }

  tags = var.tags
}

resource "azurerm_linux_virtual_machine" "runner_vm" {
  name                            = var.runner_vm_name
  resource_group_name             = var.resource_group_name
  location                        = var.location
  size                            = var.runner_vm_size
  admin_username                  = var.runner_vm_admin_username
  admin_password                  = random_password.runner_vm_admin_password.result
  computer_name                   = var.runner_vm_name
  disable_password_authentication = false
  network_interface_ids           = [azurerm_network_interface.agent_nic.id]
  custom_data                     = base64encode(file("${path.module}/runner.sh"))

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = var.runner_vm_os_disk_type
    disk_size_gb         = var.runner_vm_os_disk_size_gb
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-26_04-lts"
    sku       = "server"
    version   = "latest"
  }

  # Used by pipelines to push images to ACR (AcrPush - see acr module)
  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}
