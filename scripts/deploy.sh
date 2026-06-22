#!/usr/bin/env bash
# ══════════════════════════════════════════════════════════════════════════════
# deploy.sh  <env>  [image-tag]
#
# Full end-to-end deploy for one environment (dev or prod).
#
# Steps:
#   1. terraform init + apply for the target env
#   2. Retrieve AKS credentials
#   3. Install / upgrade NGINX ingress controller via Helm
#   4. Build and push the app image to ACR via `az acr build`
#   5. Patch the kustomize overlay with the real ACR login server
#   6. kubectl apply -k  (deploys the app)
#   7. Wait for rollout and print the ingress IP
#
# Usage:
#   bash scripts/deploy.sh dev
#   bash scripts/deploy.sh prod v1.2.3
# ══════════════════════════════════════════════════════════════════════════════
set -euo pipefail

# ── Args ───────────────────────────────────────────────────────────────────────
ENV="${1:-}"
IMAGE_TAG="${2:-latest}"

if [[ -z "${ENV}" ]]; then
  echo "Usage: $0 <env> [image-tag]"
  echo "       env: dev | prod"
  exit 1
fi

if [[ "${ENV}" != "dev" && "${ENV}" != "prod" ]]; then
  echo "Error: env must be 'dev' or 'prod', got '${ENV}'"
  exit 1
fi

# ── Resolved values ────────────────────────────────────────────────────────────
PROJECT="contpoc"
LOCATION="eastus"
ACR_NAME="acrcontpoc04b58b90"
IMAGE_NAME="contpoc-app"
RG="rg-${PROJECT}-${ENV}-eus"
AKS_CLUSTER="aks-${PROJECT}-${ENV}"
OVERLAY_DIR="k8s/overlays/${ENV}"

# ── Helpers ────────────────────────────────────────────────────────────────────
log()  { echo "  [deploy:${ENV}] $*"; }
step() { echo; echo "▶ [${ENV}] $*"; }

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "${REPO_ROOT}"

# ── 1. Terraform ───────────────────────────────────────────────────────────────
step "Terraform init + apply — ${ENV}"
terraform -chdir="terraform/envs/${ENV}" init -reconfigure
terraform -chdir="terraform/envs/${ENV}" apply \
  -var-file="${ENV}.tfvars" \
  -auto-approve
log "Terraform apply complete."

# ── 2. Kubectl credentials ─────────────────────────────────────────────────────
step "Fetching AKS credentials for ${AKS_CLUSTER}"
az aks get-credentials \
  --resource-group "${RG}" \
  --name           "${AKS_CLUSTER}" \
  --overwrite-existing
log "kubectl context updated."

# ── 3. NGINX ingress controller ────────────────────────────────────────────────
step "Installing / upgrading NGINX ingress controller"
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx 2>/dev/null || true
helm repo update
helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
  --namespace ingress-nginx \
  --create-namespace \
  --set controller.service.annotations."service\.beta\.kubernetes\.io/azure-load-balancer-health-probe-request-path"=/healthz \
  --wait \
  --timeout 5m
log "NGINX ingress controller ready."

# ── 4. Build & push image via az acr build ────────────────────────────────────
step "Building and pushing ${IMAGE_NAME}:${IMAGE_TAG} → ${ACR_NAME}"
az acr build \
  --registry "${ACR_NAME}" \
  --image    "${IMAGE_NAME}:${IMAGE_TAG}" \
  --image    "${IMAGE_NAME}:${ENV}-${IMAGE_TAG}" \
  app/
log "Image pushed."

# ── 5. Patch kustomize overlay ────────────────────────────────────────────────
step "Updating image reference in ${OVERLAY_DIR}/kustomization.yaml"
ACR_LOGIN_SERVER="${ACR_NAME}.azurecr.io"
# Replace the PLACEHOLDER_ACR token with the real ACR login server.
# Using a temp file for cross-platform compatibility.
sed "s|PLACEHOLDER_ACR|${ACR_LOGIN_SERVER}|g" \
    "${OVERLAY_DIR}/kustomization.yaml" > "${OVERLAY_DIR}/kustomization.yaml.tmp"
mv "${OVERLAY_DIR}/kustomization.yaml.tmp" "${OVERLAY_DIR}/kustomization.yaml"

# Also update the image tag
sed -i "s|newTag: .*|newTag: ${IMAGE_TAG}|g" "${OVERLAY_DIR}/kustomization.yaml"
log "kustomization.yaml updated → ${ACR_LOGIN_SERVER}/${IMAGE_NAME}:${IMAGE_TAG}"

# ── 6. Deploy to AKS ──────────────────────────────────────────────────────────
step "Deploying to AKS (${ENV})"
kubectl apply -k "${OVERLAY_DIR}"
kubectl rollout status deployment/contpoc-app \
  --namespace contpoc \
  --timeout 120s
log "Deployment rolled out."

# ── 7. Print ingress IP ───────────────────────────────────────────────────────
step "Waiting for external IP (may take 60-90 s for Azure LB to provision)..."
for i in $(seq 1 18); do
  INGRESS_IP=$(kubectl get svc ingress-nginx-controller \
    --namespace ingress-nginx \
    --output jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null || true)
  if [[ -n "${INGRESS_IP}" ]]; then
    break
  fi
  echo "  ... waiting (${i}/18)"
  sleep 10
done

echo
echo "════════════════════════════════════════════"
echo "  Deploy complete — environment: ${ENV}"
if [[ -n "${INGRESS_IP:-}" ]]; then
  echo "  App URL: http://${INGRESS_IP}/"
  echo "  Health : http://${INGRESS_IP}/health"
else
  echo "  Ingress IP not yet assigned."
  echo "  Check: kubectl get svc -n ingress-nginx"
fi
echo "════════════════════════════════════════════"
