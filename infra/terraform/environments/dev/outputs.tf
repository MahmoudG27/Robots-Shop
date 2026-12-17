# =============================================================
# Outputs - read with: terraform output  /  terraform output -raw <name>
# =============================================================

# ---------- Endpoints ----------
output "appgw_public_ip" {
  description = "Public IP of the App Gateway - point the app DNS A record here"
  value       = module.AppGateway.appgw_public_ip
}

output "appgw_fqdn" {
  description = "Azure DNS name of the App Gateway (TLS certificate host)"
  value       = module.AppGateway.appgw_fqdn
}

output "firewall_public_ip" {
  description = "All outbound traffic leaves with this IP (whitelist it on 3rd-party services)"
  value       = module.Firewall.fw_public_ip
}

output "dns_name_servers" {
  description = "Set these NS records at the domain registrar"
  value       = module.DNS.dns_name_servers
}

output "aks_name" {
  value = module.AKS.aks_name
}

output "acr_login_server" {
  value = module.ACR.acr_login_server
}

output "mysql_fqdn" {
  description = "Private FQDN of MySQL (resolves inside the VNet) - also in Key Vault as mysql-host"
  value       = var.enable_mysql ? module.MySQL[0].mysql_fqdn : null
}

output "key_vault_uri" {
  value = module.KeyVault.key_vault_uri
}

output "key_vault_name" {
  value = module.KeyVault.key_vault_name
}

output "aks_key_vault_csi_client_id" {
  description = "userAssignedIdentityID for SecretProviderClass objects in AKS"
  value       = module.AKS.key_vault_secrets_provider_identity_client_id
}

output "redis_hostname" {
  value = module.Redis.redis_hostname
}

output "storage_blob_endpoint" {
  value = module.StorageAccount.primary_blob_endpoint
}

output "runner_ssh_command" {
  description = "SSH to the runner VM through the firewall DNAT"
  value       = "ssh -p 2222 ${var.runner_vm_admin_username}@${module.Firewall.fw_public_ip}"
}

# ---------- Secrets (terraform output -raw <name>) ----------
output "mysql_admin_password" {
  value       = var.enable_mysql ? module.MySQL[0].mysql_admin_password : null
  sensitive   = true
  description = "MySQL admin password (sensitive) - also in Key Vault as mysql-admin-password"
}

output "runner_vm_admin_username_password" {
  value       = module.VirtualMachines.runner_vm_admin_username_password
  sensitive   = true
  description = "Runner VM admin password (sensitive)"
}
