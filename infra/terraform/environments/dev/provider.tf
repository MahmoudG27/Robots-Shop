terraform {
  required_version = ">= 1.9.0, < 2.0.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.14.0"
    }
    # random_password for the VM / MySQL admin passwords
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
    # time_sleep: wait for Key Vault RBAC to propagate before writing secrets
    time = {
      source  = "hashicorp/time"
      version = "~> 0.13"
    }
  }
}

provider "azurerm" {
  features {}
}