variable "subscription_id" {
  description = "Azure subscription ID."
  type        = string
  sensitive   = true
}

variable "location" {
  description = "Azure region for all shared resources."
  type        = string
  default     = "eastus"
}

variable "location_short" {
  description = "Abbreviated region name used in resource naming (e.g. 'eus' for eastus)."
  type        = string
  default     = "eus"
}

variable "project" {
  description = "Short project identifier used in resource naming."
  type        = string
  default     = "contpoc"
}

variable "acr_name" {
  description = "Globally unique name for the Azure Container Registry (5-50 lowercase alphanumeric chars)."
  type        = string
}

variable "acr_sku" {
  description = "ACR pricing tier."
  type        = string
  default     = "Standard"
}
