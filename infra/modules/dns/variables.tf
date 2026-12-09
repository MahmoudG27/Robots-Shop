variable "resource_group_name" {}
variable "location" {}

variable "environment" {
  type = string
}

variable "dns_zone_name" {
  description = "Public domain, e.g. qiwam.com (prod) or dev.qiwam.com (dev)"
  type        = string
}

variable "tags" {
  type = map(string)
}
