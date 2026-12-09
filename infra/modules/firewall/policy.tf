# =============================================================
# Firewall Policy + Rules
# Priority (lower = evaluated first):
#   100 DNAT (SSH to runner - dev only)
#   200 AKS egress
#   300 Infra subnet egress (runner + GPU VMs)
# Anything not allowed here is denied
# =============================================================

# DNS proxy = firewall can resolve FQDNs used in network rules
resource "azurerm_firewall_policy" "fw_policy" {
  name                = var.fw_policy_name
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = var.fw_sku_tier
  dns { proxy_enabled = true }
  tags = var.tags
}

# -------------------------------------------------------------
# AKS egress - minimum required by AKS + add-ons
# -------------------------------------------------------------
resource "azurerm_firewall_policy_rule_collection_group" "aks" {
  name               = "aks-egress"
  firewall_policy_id = azurerm_firewall_policy.fw_policy.id
  priority           = 200

  network_rule_collection {
    name     = "aks-network"
    priority = 100
    action   = "Allow"
    rule {
      name              = "ntp"
      protocols         = ["UDP"]
      source_addresses  = [var.aks_subnet_address]
      destination_fqdns = ["ntp.ubuntu.com"]
      destination_ports = ["123"]
    }
    rule {
      name                  = "azure-monitor"
      protocols             = ["TCP"]
      source_addresses      = [var.aks_subnet_address]
      destination_addresses = ["AzureMonitor"]
      destination_ports     = ["443"]
    }
  }

  application_rule_collection {
    name     = "aks-fqdn"
    priority = 200
    action   = "Allow"
    rule {
      name                  = "aks-required"
      source_addresses      = [var.aks_subnet_address]
      destination_fqdn_tags = ["AzureKubernetesService"]
      protocols {
        type = "Https"
        port = 443
      }
      protocols {
        type = "Http"
        port = 80
      }
    }
    # Required by the Azure Policy add-on (azure_policy_enabled = true)
    rule {
      name              = "azure-policy"
      source_addresses  = [var.aks_subnet_address]
      destination_fqdns = ["data.policy.core.windows.net", "store.policy.core.windows.net"]
      protocols {
        type = "Https"
        port = 443
      }
    }
  }
}

# -------------------------------------------------------------
# Infra subnet egress (runner VM + GPU VM)
# Add app-specific registries here (npm, pypi, nuget...) if pipelines need them
# -------------------------------------------------------------
resource "azurerm_firewall_policy_rule_collection_group" "infra" {
  name               = "infra-egress"
  firewall_policy_id = azurerm_firewall_policy.fw_policy.id
  priority           = 300

  network_rule_collection {
    name     = "infra-network"
    priority = 100
    action   = "Allow"
    rule {
      name              = "ntp"
      protocols         = ["UDP"]
      source_addresses  = [var.infra_subnet_address]
      destination_fqdns = ["ntp.ubuntu.com", "time.windows.com"]
      destination_ports = ["123"]
    }
    # Windows activation (GPU VM)
    rule {
      name              = "windows-kms"
      protocols         = ["TCP"]
      source_addresses  = [var.infra_subnet_address]
      destination_fqdns = ["azkms.core.windows.net", "kms.core.windows.net"]
      destination_ports = ["1688"]
    }
  }

  application_rule_collection {
    name     = "infra-fqdn"
    priority = 200
    action   = "Allow"

    # Ubuntu apt repositories (runner VM)
    rule {
      name             = "ubuntu-apt"
      source_addresses = [var.infra_subnet_address]
      destination_fqdns = [
        "azure.archive.ubuntu.com",
        "archive.ubuntu.com",
        "security.ubuntu.com",
        "esm.ubuntu.com",
        "motd.ubuntu.com",
      ]
      protocols {
        type = "Http"
        port = 80
      }
      protocols {
        type = "Https"
        port = 443
      }
    }

    # Tools installed by runner.sh: Azure CLI, Docker, kubectl, Helm
    rule {
      name             = "runner-tools"
      source_addresses = [var.infra_subnet_address]
      destination_fqdns = [
        "packages.microsoft.com",
        "download.docker.com",
        "dl.k8s.io",
        "cdn.dl.k8s.io",
        "get.helm.sh",
      ]
      protocols {
        type = "Https"
        port = 443
      }
    }

    # Azure DevOps agent + Azure CLI login / management plane
    rule {
      name             = "azure-devops"
      source_addresses = [var.infra_subnet_address]
      destination_fqdns = [
        "dev.azure.com",
        "*.dev.azure.com",
        "*.visualstudio.com",
        "*.vsassets.io",
        "*.vstmrblob.vsassets.io",
        "download.agent.dev.azure.com",
        "login.microsoftonline.com",
        "management.azure.com",
        "graph.microsoft.com",
      ]
      protocols {
        type = "Https"
        port = 443
      }
    }

    # Base images pulled during pipeline docker builds
    rule {
      name             = "container-registries"
      source_addresses = [var.infra_subnet_address]
      destination_fqdns = [
        "mcr.microsoft.com",
        "*.data.mcr.microsoft.com",
        "registry-1.docker.io",
        "auth.docker.io",
        "production.cloudflare.docker.com",
      ]
      protocols {
        type = "Https"
        port = 443
      }
    }

    # NVIDIA driver extension download (GPU VM)
    rule {
      name             = "gpu-driver"
      source_addresses = [var.infra_subnet_address]
      destination_fqdns = [
        "go.microsoft.com",
        "download.microsoft.com",
      ]
      protocols {
        type = "Https"
        port = 443
      }
      protocols {
        type = "Http"
        port = 80
      }
    }

    # Windows Update (GPU VM)
    rule {
      name                  = "windows-update"
      source_addresses      = [var.infra_subnet_address]
      destination_fqdn_tags = ["WindowsUpdate"]
      protocols {
        type = "Https"
        port = 443
      }
      protocols {
        type = "Http"
        port = 80
      }
    }
  }
}

# -------------------------------------------------------------
# DNAT - SSH to the runner VM (created only when ssh_allowed_ips is set)
# Usage: ssh -p 2222 <user>@<fw-public-ip>
# -------------------------------------------------------------
resource "azurerm_firewall_policy_rule_collection_group" "dnat" {
  count              = length(var.ssh_allowed_ips) > 0 ? 1 : 0
  name               = "dnat-ssh"
  firewall_policy_id = azurerm_firewall_policy.fw_policy.id
  priority           = 100

  nat_rule_collection {
    name     = "ssh-to-runner"
    priority = 100
    action   = "Dnat"
    rule {
      name                = "ssh-runner"
      protocols           = ["TCP"]
      source_addresses    = var.ssh_allowed_ips
      destination_address = azurerm_public_ip.fw_public_ip.ip_address
      destination_ports   = ["2222"]
      translated_address  = var.runner_vm_private_ip
      translated_port     = "22"
    }
  }
}
