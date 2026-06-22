variable "acr_name" {
  description = "Name of the Azure Container Registry.  Must be globally unique, 5-50 alphanumeric characters, lowercase."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{5,50}$", var.acr_name))
    error_message = "ACR name must be 5-50 lowercase alphanumeric characters."
  }
}

variable "resource_group_name" {
  description = "Name of the resource group that owns the ACR."
  type        = string
}

variable "location" {
  description = "Azure region in which to create the ACR."
  type        = string
}

variable "sku" {
  description = "ACR pricing tier: Basic, Standard, or Premium."
  type        = string
  default     = "Standard"

  validation {
    condition     = contains(["Basic", "Standard", "Premium"], var.sku)
    error_message = "ACR SKU must be one of: Basic, Standard, Premium."
  }
}

variable "tags" {
  description = "Map of tags to apply to the ACR."
  type        = map(string)
  default     = {}
}
