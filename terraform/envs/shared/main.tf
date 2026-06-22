# ══════════════════════════════════════════════════════════════════════════════
# Root config: shared
#
# Provisions the shared Azure Container Registry used by both dev and prod.
# Apply order:  shared → dev → prod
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
  tags = {
    project     = var.project
    environment = "shared"
    managed_by  = "terraform"
  }
}

# ── Resource Group ─────────────────────────────────────────────────────────────
resource "azurerm_resource_group" "shared" {
  name     = "rg-${var.project}-shared-${var.location_short}"
  location = var.location
  tags     = local.tags
}

# ── Shared ACR ─────────────────────────────────────────────────────────────────
module "acr" {
  source = "../../modules/acr"

  acr_name            = var.acr_name
  resource_group_name = azurerm_resource_group.shared.name
  location            = var.location
  sku                 = var.acr_sku
  tags                = local.tags
}
