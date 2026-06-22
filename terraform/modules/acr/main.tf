# ══════════════════════════════════════════════════════════════════════════════
# Module: acr
#
# Creates:
#   • Azure Container Registry (shared across environments)
#
# Design decision: admin_enabled = false.
#   Image pulls are authenticated via the AKS kubelet managed identity
#   (AcrPull role), and pushes via `az acr build` which uses the caller's
#   Azure AD credentials.  Admin credentials are unnecessary and disabled
#   to reduce the attack surface.
# ══════════════════════════════════════════════════════════════════════════════

resource "azurerm_container_registry" "this" {
  name                = var.acr_name
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = var.sku

  # Disable admin credentials — managed-identity auth only
  admin_enabled = false

  tags = var.tags
}
