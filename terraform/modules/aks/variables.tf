variable "cluster_name" {
  description = "Name of the AKS cluster."
  type        = string
}

variable "location" {
  description = "Azure region in which to create the cluster."
  type        = string
}

variable "resource_group_name" {
  description = "Name of the resource group that owns the cluster."
  type        = string
}

variable "dns_prefix" {
  description = "DNS prefix for the AKS API server FQDN.  Must be unique within the region."
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes version to use (e.g. '1.30').  Run `az aks get-versions -l <region>` to list available versions."
  type        = string
  default     = "1.30"
}

variable "node_count" {
  description = "Initial number of nodes in the default node pool."
  type        = number
  default     = 2

  validation {
    condition     = var.node_count >= 1 && var.node_count <= 100
    error_message = "node_count must be between 1 and 100."
  }
}

variable "vm_size" {
  description = "VM SKU for the default node pool (e.g. 'Standard_D2s_v3')."
  type        = string
  default     = "Standard_D2s_v3"
}

variable "aks_subnet_id" {
  description = "Resource ID of the subnet in which AKS node NICs are placed (Azure CNI)."
  type        = string
}

variable "acr_id" {
  description = "Resource ID of the shared ACR.  The kubelet identity is granted AcrPull on this scope."
  type        = string
}

variable "service_cidr" {
  description = "CIDR for Kubernetes ClusterIP services.  Must not overlap with any VNet address space."
  type        = string
  default     = "172.16.0.0/16"
}

variable "dns_service_ip" {
  description = "IP address for the cluster DNS service.  Must be within service_cidr."
  type        = string
  default     = "172.16.0.10"
}

variable "environment" {
  description = "Environment name (dev, prod) used in resource names and tags."
  type        = string
}

variable "tags" {
  description = "Map of tags to apply to every resource in this module."
  type        = map(string)
  default     = {}
}
