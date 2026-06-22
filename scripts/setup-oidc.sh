#!/usr/bin/env bash
# ══════════════════════════════════════════════════════════════════════════════
# setup-oidc.sh
#
# Configures Azure Workload Identity Federation for GitHub Actions.
# Run this ONCE before pushing.  It creates:
#
#   • An Azure AD App Registration  (no secret — OIDC only)
#   • Federated credentials for:
#       - pushes to the `main` branch        (build-push, deploy-dev)
#       - the `production` GitHub Environment (deploy-prod)
#       - pull requests                       (future use)
#   • A Service Principal linked to the app
#   • Role assignments:
#       - Contributor on the dev & prod resource groups  (AKS manage + deploy)
#       - AcrPush   on the shared ACR resource            (az acr build)
#
# After this script completes it prints the three secrets you must add to
# GitHub → Settings → Secrets and variables → Actions.
#
# Prerequisites:
#   • az CLI installed and logged in (`az login`)
#   • jq installed
#   • Subscription: 04b58b90-f35c-4d04-a623-aa43bf93ff11
# ══════════════════════════════════════════════════════════════════════════════
set -euo pipefail

# ── Config ─────────────────────────────────────────────────────────────────────
SUBSCRIPTION_ID="04b58b90-f35c-4d04-a623-aa43bf93ff11"
GITHUB_ORG="lovespet247"
GITHUB_REPO="Olaide"
APP_NAME="github-contpoc-oidc"

# Resource identifiers (must match Terraform-provisioned names)
ACR_NAME="acrcontpoc04b58b90"
SHARED_RG="rg-contpoc-shared-eus"
DEV_RG="rg-contpoc-dev-eus"
PROD_RG="rg-contpoc-prod-eus"

# ── Helpers ────────────────────────────────────────────────────────────────────
log()  { echo "  [oidc-setup] $*"; }
step() { echo; echo "▶ $*"; }
ok()   { echo "  ✓ $*"; }

# ── Prerequisite check ─────────────────────────────────────────────────────────
step "Checking prerequisites"
command -v az  >/dev/null || { echo "Error: az CLI not installed."; exit 1; }
command -v jq  >/dev/null || { echo "Error: jq not installed."; exit 1; }
ok "az and jq found"

# ── Set subscription ───────────────────────────────────────────────────────────
step "Setting active subscription"
az account set --subscription "${SUBSCRIPTION_ID}"
TENANT_ID=$(az account show --query tenantId -o tsv)
ok "Subscription: ${SUBSCRIPTION_ID}"
ok "Tenant ID   : ${TENANT_ID}"

# ── App Registration ───────────────────────────────────────────────────────────
step "Creating / retrieving App Registration: ${APP_NAME}"
EXISTING=$(az ad app list --display-name "${APP_NAME}" --query "[0].appId" -o tsv 2>/dev/null || true)

if [[ -n "${EXISTING}" && "${EXISTING}" != "null" ]]; then
  CLIENT_ID="${EXISTING}"
  log "App already exists — reusing (appId=${CLIENT_ID})"
else
  CLIENT_ID=$(az ad app create \
    --display-name "${APP_NAME}" \
    --query appId -o tsv)
  log "Created app (appId=${CLIENT_ID})"
fi

# Object ID used for federated credentials and SP lookup
OBJECT_ID=$(az ad app show --id "${CLIENT_ID}" --query id -o tsv)
ok "App Registration ready (objectId=${OBJECT_ID})"

# ── Service Principal ──────────────────────────────────────────────────────────
step "Creating / retrieving Service Principal"
SP_EXISTS=$(az ad sp list --filter "appId eq '${CLIENT_ID}'" --query "[0].id" -o tsv 2>/dev/null || true)
if [[ -z "${SP_EXISTS}" || "${SP_EXISTS}" == "null" ]]; then
  az ad sp create --id "${CLIENT_ID}" --output none
  log "Service Principal created"
else
  log "Service Principal already exists"
fi
SP_OBJECT_ID=$(az ad sp show --id "${CLIENT_ID}" --query id -o tsv)
ok "Service Principal ready (objectId=${SP_OBJECT_ID})"

# ── Federated credentials ──────────────────────────────────────────────────────
# Each federated credential maps a GitHub token claim to this Azure App.
# The `subject` must exactly match what GitHub embeds in its OIDC token.

add_federated_cred() {
  local name="$1"
  local subject="$2"
  local description="$3"

  EXISTING_CRED=$(az ad app federated-credential list \
    --id "${OBJECT_ID}" \
    --query "[?name=='${name}'].name" -o tsv 2>/dev/null || true)

  if [[ -n "${EXISTING_CRED}" ]]; then
    log "Federated credential '${name}' already exists — skipping"
    return
  fi

  az ad app federated-credential create \
    --id "${OBJECT_ID}" \
    --parameters "$(jq -n \
      --arg n  "${name}" \
      --arg s  "${subject}" \
      --arg d  "${description}" \
      --arg org "${GITHUB_ORG}" \
      --arg repo "${GITHUB_REPO}" \
      '{
        name: $n,
        issuer: "https://token.actions.githubusercontent.com",
        subject: $s,
        description: $d,
        audiences: ["api://AzureADTokenExchange"]
      }')" \
    --output none
  ok "Created federated credential: ${name}"
}

step "Adding federated credentials for GitHub Actions"

# push to main → build-push + deploy-dev jobs
add_federated_cred \
  "github-main-branch" \
  "repo:${GITHUB_ORG}/${GITHUB_REPO}:ref:refs/heads/main" \
  "GitHub Actions — push to main branch"

# production GitHub Environment → deploy-prod job
add_federated_cred \
  "github-env-production" \
  "repo:${GITHUB_ORG}/${GITHUB_REPO}:environment:production" \
  "GitHub Actions — production environment deployment"

# pull_request events → PR check workflows (no Azure access today, but useful for future)
add_federated_cred \
  "github-pull-request" \
  "repo:${GITHUB_ORG}/${GITHUB_REPO}:pull_request" \
  "GitHub Actions — pull request checks"

# ── Role assignments ───────────────────────────────────────────────────────────
step "Assigning Azure roles"

assign_role() {
  local role="$1"
  local scope="$2"
  local description="$3"

  EXISTING=$(az role assignment list \
    --assignee "${CLIENT_ID}" \
    --role     "${role}" \
    --scope    "${scope}" \
    --query    "[0].id" -o tsv 2>/dev/null || true)

  if [[ -n "${EXISTING}" && "${EXISTING}" != "null" ]]; then
    log "Role '${role}' on '${description}' — already assigned"
    return
  fi

  az role assignment create \
    --assignee           "${CLIENT_ID}" \
    --role               "${role}" \
    --scope              "${scope}" \
    --output             none
  ok "Assigned '${role}' on ${description}"
}

# AcrPush on the shared ACR — allows `az acr build` to push images
ACR_ID=$(az acr show --name "${ACR_NAME}" --query id -o tsv 2>/dev/null || true)
if [[ -n "${ACR_ID}" ]]; then
  assign_role "AcrPush" "${ACR_ID}" "shared ACR (${ACR_NAME})"
else
  echo "  ⚠ ACR '${ACR_NAME}' not found — run 'make shared-up' first, then re-run this script."
fi

# Contributor on dev resource group — create/manage AKS resources, get credentials
DEV_RG_ID=$(az group show --name "${DEV_RG}" --query id -o tsv 2>/dev/null || true)
if [[ -n "${DEV_RG_ID}" ]]; then
  assign_role "Contributor" "${DEV_RG_ID}" "dev resource group (${DEV_RG})"
else
  echo "  ⚠ Resource group '${DEV_RG}' not found — run 'make dev-infra' first, then re-run."
fi

# Contributor on prod resource group
PROD_RG_ID=$(az group show --name "${PROD_RG}" --query id -o tsv 2>/dev/null || true)
if [[ -n "${PROD_RG_ID}" ]]; then
  assign_role "Contributor" "${PROD_RG_ID}" "prod resource group (${PROD_RG})"
else
  echo "  ⚠ Resource group '${PROD_RG}' not found — run 'make prod-infra' first, then re-run."
fi

# ── Print secrets ──────────────────────────────────────────────────────────────
echo
echo "════════════════════════════════════════════════════════════════"
echo "  OIDC setup complete.  Add these 3 secrets to GitHub:"
echo ""
echo "  Repository → Settings → Secrets and variables → Actions"
echo "  ─────────────────────────────────────────────────────────"
echo "  AZURE_CLIENT_ID       = ${CLIENT_ID}"
echo "  AZURE_TENANT_ID       = ${TENANT_ID}"
echo "  AZURE_SUBSCRIPTION_ID = ${SUBSCRIPTION_ID}"
echo "════════════════════════════════════════════════════════════════"
echo ""
echo "  Next steps:"
echo "  1. Add the 3 secrets above to GitHub."
echo "  2. Create GitHub Environments:"
echo "     Settings → Environments → New environment"
echo "       • development  (no protection rules)"
echo "       • production   (add yourself as Required reviewer)"
echo "  3. Push to main — the pipeline will trigger automatically."
echo "════════════════════════════════════════════════════════════════"
