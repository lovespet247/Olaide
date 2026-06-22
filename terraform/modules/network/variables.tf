variable "vnet_name" {
  description = "Name of the virtual network."
  type        = string
}

variable "location" {
  description = "Azure region in which to create resources."
  type        = string
}

variable "resource_group_name" {
  description = "Name of the resource group that owns these resources."
  type        = string
}

variable "vnet_address_space" {
  description = "CIDR block for the virtual network (e.g. '10.10.0.0/16')."
  type        = string
}

variable "aks_subnet_cidr" {
  description = "CIDR block for the AKS node-pool subnet.  Must fit inside vnet_address_space."
  type        = string
}

variable "environment" {
  description = "Environment name used in resource names and tags (e.g. 'dev', 'prod')."
  type        = string
}

variable "tags" {
  description = "Map of tags to apply to every resource in this module."
  type        = map(string)
  default     = {}
}
