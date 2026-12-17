# =============================================================
# Firewall Policy + Rules
# Priority (lower = evaluated first):
#   100 DNAT (SSH to runner - dev only)
#   200 AKS egress
#   300 Infra subnet egress (GitHub Actions runner VM)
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

    # Public images used by the Helm chart / monitoring / ArgoCD
    # (mysql, mongo, redis, rabbitmq, exporters -> Docker Hub;
    #  prometheus stack, argocd -> quay.io / registry.k8s.io / ghcr.io).
    # App images come from ACR through its private endpoint (no rule needed)
    rule {
      name             = "container-images"
      source_addresses = [var.aks_subnet_address]
      destination_fqdns = [
        "registry-1.docker.io",
        "auth.docker.io",
        "production.cloudflare.docker.com",
        "production.cloudfront.docker.com", # Docker Hub layer CDN (blobs redirect here)
        "quay.io",
        "*.quay.io",
        "registry.k8s.io",
        "cdn.registry.k8s.io",           # registry.k8s.io redirects layer downloads here (kube-state-metrics)
        "public.ecr.aws",                # ArgoCD's redis image
        "d2glxqk2uabbnd.cloudfront.net", # public.ecr.aws layer CDN
        "*.pkg.dev",
        "ghcr.io",
        "pkg-containers.githubusercontent.com",
      ]
      protocols {
        type = "Https"
        port = 443
      }
    }

    # ArgoCD: Git repo (GitHub) + Helm chart repos (GitHub Pages / releases)
    rule {
      name             = "gitops-sources"
      source_addresses = [var.aks_subnet_address]
      destination_fqdns = [
        "github.com",
        "api.github.com",
        "codeload.github.com",
        "*.github.io",
        "objects.githubusercontent.com",
        "release-assets.githubusercontent.com",
        "raw.githubusercontent.com",
        "charts.jetstack.io", # cert-manager Helm chart
      ]
      protocols {
        type = "Https"
        port = 443
      }
    }

    # cert-manager: Let's Encrypt ACME API (certificates for the ingress)
    rule {
      name             = "letsencrypt"
      source_addresses = [var.aks_subnet_address]
      destination_fqdns = [
        "acme-v02.api.letsencrypt.org",
        "acme-staging-v02.api.letsencrypt.org",
      ]
      protocols {
        type = "Https"
        port = 443
      }
    }

    # Our own ingress hostname: traffic from pods to the App Gateway public IP
    # leaves through the firewall too (cert-manager self-check calls
    # http://<host>/.well-known/acme-challenge/... before Let's Encrypt does)
    dynamic "rule" {
      for_each = length(var.app_fqdns) > 0 ? [1] : []
      content {
        name              = "own-ingress"
        source_addresses  = [var.aks_subnet_address]
        destination_fqdns = var.app_fqdns
        protocols {
          type = "Http"
          port = 80
        }
        protocols {
          type = "Https"
          port = 443
        }
      }
    }
  }
}

# -------------------------------------------------------------
# Infra subnet egress (GitHub Actions runner VM)
# CI builds the service images here, so the package registries used by the
# Dockerfiles (npm, PyPI, Maven, Packagist, Go, Debian/Alpine) are allowed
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
      destination_fqdns = ["ntp.ubuntu.com"]
      destination_ports = ["123"]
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
        "api.snapcraft.io", # CI installs yq with snap (ArgoCD.yml)
        "get.trivy.dev",    # trivy-action downloads the Trivy binary from here (redirects to GitHub releases)
        "*.snapcraftcontent.com",
      ]
      protocols {
        type = "Https"
        port = 443
      }
    }

    # Azure CLI login (az login --identity) + management plane
    rule {
      name             = "azure-management"
      source_addresses = [var.infra_subnet_address]
      destination_fqdns = [
        "login.microsoftonline.com",
        "management.azure.com",
        "graph.microsoft.com",
      ]
      protocols {
        type = "Https"
        port = 443
      }
    }

    # GitHub Actions self-hosted runner (job queue, logs, artifacts/cache,
    # actions download, runner self-update)
    rule {
      name             = "github-actions"
      source_addresses = [var.infra_subnet_address]
      destination_fqdns = [
        "github.com",
        "api.github.com",
        "codeload.github.com",
        "*.actions.githubusercontent.com",
        "pkg.actions.githubusercontent.com",
        "results-receiver.actions.githubusercontent.com",
        "objects.githubusercontent.com",
        "objects-origin.githubusercontent.com",
        "github-releases.githubusercontent.com",
        "release-assets.githubusercontent.com",
        "github-registry-files.githubusercontent.com",
        "raw.githubusercontent.com", # kubectl apply -f of upstream manifests (ArgoCD install)
        "*.blob.core.windows.net",   # Actions artifacts / cache storage
        "ghcr.io",
        "pkg-containers.githubusercontent.com",
      ]
      protocols {
        type = "Https"
        port = 443
      }
    }

    # Dependencies downloaded inside the service Dockerfiles during CI builds
    rule {
      name             = "build-dependencies"
      source_addresses = [var.infra_subnet_address]
      destination_fqdns = [
        "registry.npmjs.org", # cart, catalogue, user
        "pypi.org",           # payment, load-gen
        "files.pythonhosted.org",
        "repo.maven.apache.org", # shipping
        "repo1.maven.org",
        "repo.packagist.org", # ratings (composer)
        "packagist.org",
        "pecl.php.net",     # ratings (pecl install redis)
        "proxy.golang.org", # dispatch
        "sum.golang.org",
        "storage.googleapis.com",
        "deb.debian.org", # apt in debian-based images
        "security.debian.org",
        "dl-cdn.alpinelinux.org", # apk in alpine-based images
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
        "production.cloudfront.docker.com", # Docker Hub layer CDN (blobs redirect here)
      ]
      protocols {
        type = "Https"
        port = 443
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
