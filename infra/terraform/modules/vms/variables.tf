# inheritance from root module
variable "resource_group_name" {}
variable "location" {}

variable "infra_subnet_id" {}

variable "environment" {
  type = string
}

################################

# GitHub Actions self-hosted runner VM
variable "runner_vm_name" {
  type = string
}

variable "runner_vm_size" {
  type = string
}

variable "runner_vm_admin_username" {
  type = string
}

variable "runner_vm_os_disk_type" {
  type = string
}

variable "runner_vm_os_disk_size_gb" {
  type = number
}

variable "runner_vm_private_ip" {
  type = string
}

################################

variable "tags" {
  type = map(string)
}
