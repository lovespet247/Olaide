#!/usr/bin/env bash
# ══════════════════════════════════════════════════════════════════════════════
# destroy.sh  <env|all>
#
# Cleanly removes Azure resources in reverse-apply order.
#
#   destroy.sh dev      — removes only the dev environment
#   destroy.sh prod     — removes only the prod environment
#   destroy.sh all      — removes dev, prod, shared, and the TF state backend
#
# The TF state backend (storage account) is only deleted when `all` is passed,
# and only after all environment state files have been removed.
# ══════════════════════════════════════════════════════════════════════════════
set -euo pipefail

TARGET="${1:-}"

if [[ -z "${TARGET}" ]]; then
  echo "Usage: $0 <env|all>"
  echo "       env: dev | prod | all"
  exit 1
fi

# ── Config ─────────────────────────────────────────────────────────────────────
TF_STATE_RG="rg-contpoc-tfstate"
TF_STATE_SA="stcontpoc04b58b90"

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "${REPO_ROOT}"

# ── Helpers ────────────────────────────────────────────────────────────────────
log()  { echo "  [destroy] $*"; }
step() { echo; echo "▶ $*"; }

destroy_env() {
  local env="$1"
  step "Destroying ${env} environment"

  # Remove Kubernetes resources first (avoids orphaned Azure LBs)
  if kubectl config get-contexts "aks-contpoc-${env}" &>/dev/null 2>&1; then
    log "Removing Kubernetes resources for ${env}..."
    kubectl delete -k "k8s/overlays/${env}" --ignore-not-found || true
    helm uninstall ingress-nginx --namespace ingress-nginx 2>/dev/null || true
  fi

  terraform -chdir="terraform/envs/${env}" init -reconfigure
  terraform -chdir="terraform/envs/${env}" destroy \
    -var-file="${env}.tfvars" \
    -auto-approve
  log "${env} destroyed."
}

destroy_shared() {
  step "Destroying shared environment (ACR)"
  terraform -chdir="terraform/envs/shared" init -reconfigure
  terraform -chdir="terraform/envs/shared" destroy \
    -var-file="shared.tfvars" \
    -auto-approve
  log "Shared destroyed."
}

destroy_backend() {
  step "Deleting Terraform state backend (storage account + resource group)"
  log "WARNING: This permanently deletes all Terraform state files."
  read -r -p "  Type 'yes' to confirm: " CONFIRM
  if [[ "${CONFIRM}" != "yes" ]]; then
    echo "Aborted."
    exit 0
  fi
  az group delete \
    --name     "${TF_STATE_RG}" \
    --yes \
    --no-wait
  log "Resource group '${TF_STATE_RG}' deletion initiated."
}

# ── Dispatch ───────────────────────────────────────────────────────────────────
case "${TARGET}" in
  dev)
    destroy_env dev
    ;;
  prod)
    destroy_env prod
    ;;
  all)
    destroy_env dev
    destroy_env prod
    destroy_shared
    destroy_backend
    ;;
  *)
    echo "Error: unknown target '${TARGET}'.  Use: dev | prod | all"
    exit 1
    ;;
esac

echo
echo "════════════════════════════════════════════"
echo "  Destroy complete — target: ${TARGET}"
echo "════════════════════════════════════════════"
