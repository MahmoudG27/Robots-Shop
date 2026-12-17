variable "resource_group_name" {}
variable "location" {}

variable "appgw_subnet" {}

variable "environment" {
  type = string
}

#################################

variable "appgw_name" {
  type = string
}

variable "appgw_ip_name" {
  type = string
}

variable "waf_policy_name" {
  type = string
}

variable "appgw_sku" {
  type = string
}

variable "appgw_zones" {
  type        = list(string)
  description = "Availability zones for the App Gateway and its public IP"
  default     = ["1", "2", "3"]
}

variable "appgw_min_capacity" {
  type        = number
  description = "Minimum autoscale instances (2 recommended for production SLA)"
  default     = 2
}

variable "appgw_max_capacity" {
  type        = number
  description = "Maximum autoscale instances"
  default     = 5
}

#################################
# WAF Policy

variable "waf_mode" {
  type        = string
  description = "Detection = log only, Prevention = block"
  default     = "Prevention"

  validation {
    condition     = contains(["Detection", "Prevention"], var.waf_mode)
    error_message = "waf_mode must be either Detection or Prevention."
  }
}

variable "waf_file_upload_limit_mb" {
  type    = number
  default = 100
}

variable "waf_max_request_body_kb" {
  type    = number
  default = 128
}

variable "tags" {
  type    = map(string)
  default = {}
}

variable "appgw_dns_label" {
  description = "DNS label for the App Gateway public IP (<label>.<region>.cloudapp.azure.com). Must be unique in the region; null = no DNS name"
  type        = string
  default     = null
}
