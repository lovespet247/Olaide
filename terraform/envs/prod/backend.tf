# Remote state backend for the PROD environment
# This file is static — Terraform does not allow variables in backend blocks.
# Run `scripts/bootstrap-backend.sh` once before `terraform init` here.
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-contpoc-tfstate"
    storage_account_name = "stcontpoc04b58b90"
    container_name       = "tfstate"
    key                  = "prod/terraform.tfstate"
  }
}
