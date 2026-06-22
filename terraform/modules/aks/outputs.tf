output "cluster_name" {
  description = "Name of the AKS cluster."
  value       = azurerm_kubernetes_cluster.this.name
}

output "cluster_id" {
  description = "Resource ID of the AKS cluster."
  value       = azurerm_kubernetes_cluster.this.id
}

output "kube_config_raw" {
  description = "Raw kubeconfig for the cluster.  Use `az aks get-credentials` instead of storing this."
  value       = azurerm_kubernetes_cluster.this.kube_config_raw
  sensitive   = true
}

output "host" {
  description = "Kubernetes API server endpoint."
  value       = azurerm_kubernetes_cluster.this.kube_config[0].host
  sensitive   = true
}

output "kubelet_identity_object_id" {
  description = "Object ID of the auto-created kubelet managed identity (used for AcrPull)."
  value       = azurerm_kubernetes_cluster.this.kubelet_identity[0].object_id
}

output "cluster_identity_principal_id" {
  description = "Principal ID of the user-assigned control-plane managed identity."
  value       = azurerm_user_assigned_identity.cluster.principal_id
}

output "node_resource_group" {
  description = "Name of the auto-generated resource group that holds AKS node VMs and NICs."
  value       = azurerm_kubernetes_cluster.this.node_resource_group
}
