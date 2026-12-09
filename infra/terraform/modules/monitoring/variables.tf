variable "resource_group_name" {}
variable "location" {}

variable "environment" {}

variable "log_analytics_name" {
  type = string
}

variable "app_insights_name" {
  type = string
}

variable "tags" {
  type = map(string)
}
