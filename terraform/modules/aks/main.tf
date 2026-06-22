# ══════════════════════════════════════════════════════════════════════════════
# Module: aks
#
# Creates:
#   • User-assigned managed identity for the AKS control plane
#   • Network Contributor role on the AKS subnet (required for Azure CNI)
#   • AKS cluster (Azure CNI, Standard LB, System-assigned kubelet identity)
#   • AcrPull role on the shared ACR for the kubelet identity
#
# Identity strategy:
#   The cluster control-plane uses a user-assigned identity so we can grant
#   Network Contributor on the subnet BEFORE the cluster is created (avoiding
#   the chicken-and-egg problem that exists with SystemAssigned + Azure CNI).
#   The kubelet still gets its own auto-created identity; we grant that
#   identity AcrPull on the ACR so nodes can pull images without secrets.
# ══════════════════════════════════════════════════════════════════════════════

# ── Control-Plane Identity ─────────────────────────────────────────────────────
resource "azurerm_user_assigned_identity" "cluster" {
  name                = "id-aks-${var.environment}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

# ── Network Contributor on the AKS subnet ─────────────────────────────────────
# Azure CNI places node NICs directly in the VNet subnet and manages route
# tables; the cluster identity must have Network Contributor to do this.
resource "azurerm_role_assignment" "cluster_network_contributor" {
  scope                = var.aks_subnet_id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.cluster.principal_id

  depends_on = [azurerm_user_assigned_identity.cluster]
}

# ── AKS Cluster ────────────────────────────────────────────────────────────────
resource "azurerm_kubernetes_cluster" "this" {
  name                = var.cluster_name
  location            = var.location
  resource_group_name = var.resource_group_name
  dns_prefix          = var.dns_prefix
  kubernetes_version  = var.kubernetes_version

  # ── Default (system) node pool ──────────────────────────────────────────────
  default_node_pool {
    name            = "system"
    node_count      = var.node_count
    vm_size         = var.vm_size
    vnet_subnet_id  = var.aks_subnet_id
    os_disk_size_gb = 50
    max_pods        = 30               # Azure CNI: keeps subnet IP usage predictable

    upgrade_settings {
      max_surge = "10%"
    }
  }

  # ── Control-plane identity (user-assigned) ───────────────────────────────────
  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.cluster.id]
  }

  # ── Azure CNI networking ─────────────────────────────────────────────────────
  network_profile {
    network_plugin    = "azure"
    network_policy    = "azure"
    load_balancer_sku = "standard"
    service_cidr      = var.service_cidr
    dns_service_ip    = var.dns_service_ip
  }

  tags = var.tags

  lifecycle {
    # Ignore node_count drift caused by the Cluster Autoscaler or manual scaling
    ignore_changes = [
      default_node_pool[0].node_count,
    ]
  }

  depends_on = [
    azurerm_role_assignment.cluster_network_contributor,
  ]
}

# ── AcrPull: kubelet identity → shared ACR ────────────────────────────────────
# The kubelet identity (auto-created by AKS) is what actually pulls images
# from ACR.  The control-plane identity is NOT used for image pulls.
resource "azurerm_role_assignment" "aks_acr_pull" {
  scope                = var.acr_id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_kubernetes_cluster.this.kubelet_identity[0].object_id

  depends_on = [azurerm_kubernetes_cluster.this]
}
