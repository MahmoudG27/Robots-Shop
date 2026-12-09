# inheritance from root module
variable "resource_group_name" {}
variable "location" {}

variable "infra_subnet_id" {}

variable "environment" {
  type = string
}

################################

# Azure DevOps Runner VM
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

# GPU VM - all optional, only used when enable_gpu_vm = true
variable "enable_gpu_vm" {
  type    = bool
  default = true
}

variable "gpu_vm_name" {
  type    = string
  default = null
}

variable "gpu_vm_size" {
  type    = string
  default = null
}

variable "gpu_vm_admin_username" {
  type    = string
  default = null
}

variable "gpu_vm_os_disk_type" {
  type    = string
  default = null
}

variable "gpu_vm_os_disk_size_gb" {
  type    = number
  default = null
}

variable "gpu_vm_image_sku" {
  type    = string
  default = null
}

variable "gpu_vm_private_ip" {
  type    = string
  default = null
}

################################

variable "tags" {
  type = map(string)
}
