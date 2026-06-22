#!/usr/bin/env bash
# ══════════════════════════════════════════════════════════════════════════════
# bootstrap-backend.sh
#
# Creates the Azure Storage Account that stores all Terraform remote state.
# Run this ONCE before running `terraform init` in any environment.
#
# Prerequisites: `az` CLI installed and logged in (`az login`)
# ══════════════════════════════════════════════════════════════════════════════
set -euo pipefail

# ── Config ─────────────────────────────────────────────────────────────────────
SUBSCRIPTION_ID="04b58b90-f35c-4d04-a623-aa43bf93ff11"
LOCATION="eastus"
TF_STATE_RG="rg-contpoc-tfstate"
TF_STATE_SA="stcontpoc04b58b90"          # globally unique: st + project + sub prefix
TF_STATE_CONTAINER="tfstate"

# ── Helpers ────────────────────────────────────────────────────────────────────
log()  { echo "  [bootstrap] $*"; }
step() { echo; echo "▶ $*"; }

# ── Main ───────────────────────────────────────────────────────────────────────
step "Setting active subscription"
az account set --subscription "${SUBSCRIPTION_ID}"
log "Subscription: ${SUBSCRIPTION_ID}"

step "Creating resource group: ${TF_STATE_RG}"
az group create \
  --name        "${TF_STATE_RG}" \
  --location    "${LOCATION}" \
  --output      none
log "Done."

step "Creating storage account: ${TF_STATE_SA}"
az storage account create \
  --name                   "${TF_STATE_SA}" \
  --resource-group         "${TF_STATE_RG}" \
  --location               "${LOCATION}" \
  --sku                    "Standard_LRS" \
  --kind                   "StorageV2" \
  --min-tls-version        "TLS1_2" \
  --allow-blob-public-access false \
  --output                 none
log "Done."

step "Creating blob container: ${TF_STATE_CONTAINER}"
az storage container create \
  --name         "${TF_STATE_CONTAINER}" \
  --account-name "${TF_STATE_SA}" \
  --auth-mode    "login" \
  --output       none
log "Done."

echo
echo "════════════════════════════════════════════"
echo "  Terraform state backend is ready."
echo "  Resource Group : ${TF_STATE_RG}"
echo "  Storage Account: ${TF_STATE_SA}"
echo "  Container      : ${TF_STATE_CONTAINER}"
echo "  Next step      : make shared-up"
echo "════════════════════════════════════════════"
