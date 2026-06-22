variable "subscription_id" {
  description = "Azure subscription ID."
  type        = string
  sensitive   = true
}

variable "location" {
  description = "Azure region for all PROD resources."
  type        = string
  default     = "eastus"
}

variable "location_short" {
  description = "Abbreviated region name used in resource naming (e.g. 'eus')."
  type        = string
  default     = "eus"
}

variable "project" {
  description = "Short project identifier used in resource naming."
  type        = string
  default     = "contpoc"
}

variable "environment" {
  description = "Environment name — must be 'prod'."
  type        = string
  default     = "prod"
}

variable "vnet_address_space" {
  description = "CIDR block for the PROD virtual network."
  type        = string
  default     = "10.20.0.0/16"
}

variable "aks_subnet_cidr" {
  description = "CIDR block for the PROD AKS node-pool subnet.  Must fit within vnet_address_space."
  type        = string
  default     = "10.20.0.0/22"
}

variable "kubernetes_version" {
  description = "Kubernetes version for the PROD AKS cluster."
  type        = string
  default     = "1.30"
}

variable "node_count" {
  description = "Number of nodes in the PROD node pool."
  type        = number
  default     = 3
}

variable "vm_size" {
  description = "VM SKU for PROD nodes (larger than dev)."
  type        = string
  default     = "Standard_D4s_v3"
}

variable "service_cidr" {
  description = "CIDR for Kubernetes ClusterIP services.  Must not overlap with any VNet."
  type        = string
  default     = "172.16.0.0/16"
}

variable "dns_service_ip" {
  description = "Cluster DNS service IP.  Must be within service_cidr."
  type        = string
  default     = "172.16.0.10"
}
