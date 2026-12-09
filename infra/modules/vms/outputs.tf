# Runner VM admin password
output "runner_vm_admin_username_password" {
  value       = random_password.runner_vm_admin_password.result
  sensitive   = true
  description = "Runner VM admin password (sensitive)"
}

# GPU VM admin password (null when the GPU VM is disabled)
output "gpu_vm_admin_username_password" {
  value       = one(random_password.gpu_vm_admin_password[*].result)
  sensitive   = true
  description = "GPU VM admin password (sensitive)"
}

# Runner managed identity - granted AcrPush in the acr module
output "runner_vm_identity_id" {
  value       = azurerm_linux_virtual_machine.runner_vm.identity[0].principal_id
  description = "Runner VM identity principal ID"
}
