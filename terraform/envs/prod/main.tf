# ══════════════════════════════════════════════════════════════════════════════
# Root config: prod
#
# Provisions the PROD environment:
#   • Resource group
#   • VNet 10.20.0.0/16 with AKS subnet 10.20.0.0/22  (isolated from dev)
#   • AKS cluster (3 nodes, Standard_D4s_v3)
#
# Reads shared ACR details from the `shared` remote state.
# Apply order:  shared → prod  (dev and prod are independent)
# ══════════════════════════════════════════════════════════════════════════════

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 3.90, < 5.0"
    }
  }
}

provider "azurerm" {
  subscription_id = var.subscription_id
  features {}
}

# ── Locals ─────────────────────────────────────────────────────────────────────
locals {
  tf_state_storage_account = "stcontpoc04b58b90"

  tags = {
    project     = var.project
    environment = var.environment
    managed_by  = "terraform"
  }
}

# ── Shared state — pull ACR outputs ────────────────────────────────────────────
data "terraform_remote_state" "shared" {
  backend = "azurerm"

  config = {
    resource_group_name  = "rg-contpoc-tfstate"
    storage_account_name = local.tf_state_storage_account
    container_name       = "tfstate"
    key                  = "shared/terraform.tfstate"
  }
}

# ── Resource Group ─────────────────────────────────────────────────────────────
resource "azurerm_resource_group" "this" {
  name     = "rg-${var.project}-${var.environment}-${var.location_short}"
  location = var.location
  tags     = local.tags
}

# ── Network module ─────────────────────────────────────────────────────────────
module "network" {
  source = "../../modules/network"

  vnet_name           = "vnet-${var.project}-${var.environment}"
  location            = var.location
  resource_group_name = azurerm_resource_group.this.name
  vnet_address_space  = var.vnet_address_space
  aks_subnet_cidr     = var.aks_subnet_cidr
  environment         = var.environment
  tags                = local.tags
}

# ── AKS module ─────────────────────────────────────────────────────────────────
module "aks" {
  source = "../../modules/aks"

  cluster_name        = "aks-${var.project}-${var.environment}"
  location            = var.location
  resource_group_name = azurerm_resource_group.this.name
  dns_prefix          = "${var.project}-${var.environment}"
  kubernetes_version  = var.kubernetes_version
  node_count          = var.node_count
  vm_size             = var.vm_size
  aks_subnet_id       = module.network.aks_subnet_id
  acr_id              = data.terraform_remote_state.shared.outputs.acr_id
  service_cidr        = var.service_cidr
  dns_service_ip      = var.dns_service_ip
  environment         = var.environment
  tags                = local.tags
}
