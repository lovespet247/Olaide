output "acr_id" {
  description = "Resource ID of the shared ACR.  Referenced by dev and prod via terraform_remote_state."
  value       = module.acr.acr_id
}

output "acr_login_server" {
  description = "Login server hostname of the shared ACR (e.g. 'acrcontpoc04b58b90.azurecr.io')."
  value       = module.acr.acr_login_server
}

output "acr_name" {
  description = "Name of the shared ACR."
  value       = module.acr.acr_name
}

output "shared_resource_group" {
  description = "Name of the shared resource group."
  value       = azurerm_resource_group.shared.name
}
