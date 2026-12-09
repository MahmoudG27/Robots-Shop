variable "resource_group_name" {}
variable "location" {}

variable "environment" {
  type = string
}

variable "dns_zone_name" {
  description = "Public domain, e.g. robotshop.com (prod) or dev.robotshop.com (dev)"
  type        = string
}

variable "tags" {
  type = map(string)
}
