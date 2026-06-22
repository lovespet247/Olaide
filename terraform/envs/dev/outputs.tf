output "resource_group_name" {
  description = "Name of the DEV resource group."
  value       = azurerm_resource_group.this.name
}

output "aks_cluster_name" {
  description = "Name of the DEV AKS cluster."
  value       = module.aks.cluster_name
}

output "acr_login_server" {
  description = "Login server of the shared ACR."
  value       = data.terraform_remote_state.shared.outputs.acr_login_server
}

output "acr_name" {
  description = "Name of the shared ACR."
  value       = data.terraform_remote_state.shared.outputs.acr_name
}

output "vnet_id" {
  description = "Resource ID of the DEV VNet."
  value       = module.network.vnet_id
}

output "kubectl_credentials_command" {
  description = "Run this command to configure kubectl for the DEV cluster."
  value       = "az aks get-credentials --resource-group ${azurerm_resource_group.this.name} --name ${module.aks.cluster_name} --overwrite-existing"
}
