# inheritance from root module
variable "resource_group_name" {}
variable "location" {}

variable "firewall_subnet_id" {}
variable "aks_subnet_address" {} # source range for AKS egress rules

# Public names of our own ingress (App Gateway). Pods reach them through the
# firewall, e.g. cert-manager's HTTP-01 self-check before Let's Encrypt validates
variable "app_fqdns" {
  type    = list(string)
  default = []
}
variable "infra_subnet_address" {} # source range for VM egress rules

variable "environment" {
  type = string
}

################################

# Firewall variables
variable "fw_public_ip_name" {
  type = string
}

variable "fw_name" {
  type = string
}

variable "fw_policy_name" {
  type = string
}

variable "fw_sku_tier" {
  type = string
}

variable "fw_zones" {
  description = "Availability zones for the firewall and its public IP"
  type        = list(string)
  default     = ["1", "2", "3"]
}

################################

# SSH access to the runner VM through the firewall (DNAT)
variable "ssh_allowed_ips" {
  description = "Public IPs allowed to SSH to the runner VM on <fw-public-ip>:2222. Empty = DNAT disabled (prod)"
  type        = list(string)
  default     = []
}

variable "runner_vm_private_ip" {
  description = "DNAT target - required only when ssh_allowed_ips is set"
  type        = string
  default     = null
}

variable "tags" {
  type    = map(string)
  default = {}
}
