# ══════════════════════════════════════════════════════════════════════════════
# Makefile — Azure Containerisation POC
#
# Usage:
#   make help          Show all targets
#   make local-up      Run app locally via docker compose
#   make bootstrap     Create Terraform state backend (run once)
#   make shared-up     Provision shared ACR
#   make dev-all       Full dev deploy (infra + ingress + image + app)
#   make prod-all      Full prod deploy
#   make destroy-all   Tear down everything
# ══════════════════════════════════════════════════════════════════════════════

# ── Variables ──────────────────────────────────────────────────────────────────
PROJECT    := contpoc
ACR_NAME   := acrcontpoc04b58b90
IMAGE_NAME := contpoc-app
IMAGE_TAG  ?= latest

ACR_LOGIN_SERVER := $(ACR_NAME).azurecr.io

TF_SHARED := terraform -chdir=terraform/envs/shared
TF_DEV    := terraform -chdir=terraform/envs/dev
TF_PROD   := terraform -chdir=terraform/envs/prod

.PHONY: help \
        local-up local-down \
        bootstrap \
        shared-up shared-down \
        dev-infra dev-ingress dev-push dev-deploy dev-test dev-all dev-down \
        prod-infra prod-ingress prod-push prod-deploy prod-test prod-all prod-down \
        destroy-all \
        fmt validate

# ── Default ────────────────────────────────────────────────────────────────────
.DEFAULT_GOAL := help

# ── Help ───────────────────────────────────────────────────────────────────────
help: ## Print this help message
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) \
	  | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-20s\033[0m %s\n", $$1, $$2}'

# ── Local development ──────────────────────────────────────────────────────────
local-up: ## Run the app locally with docker compose (http://localhost:5000)
	docker compose -f app/docker-compose.yml up --build

local-down: ## Stop the local docker compose stack
	docker compose -f app/docker-compose.yml down

# ── Bootstrap (run once) ───────────────────────────────────────────────────────
bootstrap: ## Create Azure Storage Account for Terraform remote state (run once)
	bash scripts/bootstrap-backend.sh

# ── Shared environment (ACR) ───────────────────────────────────────────────────
shared-up: ## Provision the shared ACR
	$(TF_SHARED) init -reconfigure
	$(TF_SHARED) apply -var-file=shared.tfvars -auto-approve

shared-down: ## Destroy the shared ACR (run after dev-down and prod-down)
	$(TF_SHARED) init -reconfigure
	$(TF_SHARED) destroy -var-file=shared.tfvars -auto-approve

# ── Dev environment ────────────────────────────────────────────────────────────
dev-infra: ## Provision dev VNet + AKS, configure kubectl
	$(TF_DEV) init -reconfigure
	$(TF_DEV) apply -var-file=dev.tfvars -auto-approve
	az aks get-credentials \
	  --resource-group rg-$(PROJECT)-dev-eus \
	  --name           aks-$(PROJECT)-dev \
	  --overwrite-existing

dev-ingress: ## Install NGINX ingress controller in dev cluster
	helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx 2>/dev/null || true
	helm repo update
	helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
	  --namespace ingress-nginx --create-namespace \
	  --set controller.service.annotations."service\.beta\.kubernetes\.io/azure-load-balancer-health-probe-request-path"=/healthz \
	  --wait --timeout 5m

dev-push: ## Build and push the app image to ACR (dev tag)
	az acr build \
	  --registry $(ACR_NAME) \
	  --image    $(IMAGE_NAME):$(IMAGE_TAG) \
	  --image    $(IMAGE_NAME):dev-$(IMAGE_TAG) \
	  app/

dev-deploy: ## Deploy app to dev AKS via kustomize
	sed -i "s|PLACEHOLDER_ACR|$(ACR_LOGIN_SERVER)|g" k8s/overlays/dev/kustomization.yaml || \
	  sed -i "" "s|PLACEHOLDER_ACR|$(ACR_LOGIN_SERVER)|g" k8s/overlays/dev/kustomization.yaml
	sed -i "s|newTag: .*|newTag: $(IMAGE_TAG)|" k8s/overlays/dev/kustomization.yaml || \
	  sed -i "" "s|newTag: .*|newTag: $(IMAGE_TAG)|" k8s/overlays/dev/kustomization.yaml
	kubectl apply -k k8s/overlays/dev
	kubectl rollout status deployment/contpoc-app -n contpoc --timeout=120s

dev-test: ## Print the dev ingress IP
	@echo "Dev ingress IP:"
	@kubectl get svc ingress-nginx-controller -n ingress-nginx \
	  --output jsonpath='{.status.loadBalancer.ingress[0].ip}'
	@echo

dev-all: shared-up dev-infra dev-ingress dev-push dev-deploy dev-test ## Full dev deploy (shared + infra + ingress + image + app)

dev-down: ## Destroy the dev environment
	$(TF_DEV) init -reconfigure
	$(TF_DEV) destroy -var-file=dev.tfvars -auto-approve

# ── Prod environment ───────────────────────────────────────────────────────────
prod-infra: ## Provision prod VNet + AKS, configure kubectl
	$(TF_PROD) init -reconfigure
	$(TF_PROD) apply -var-file=prod.tfvars -auto-approve
	az aks get-credentials \
	  --resource-group rg-$(PROJECT)-prod-eus \
	  --name           aks-$(PROJECT)-prod \
	  --overwrite-existing

prod-ingress: ## Install NGINX ingress controller in prod cluster
	helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx 2>/dev/null || true
	helm repo update
	helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
	  --namespace ingress-nginx --create-namespace \
	  --set controller.service.annotations."service\.beta\.kubernetes\.io/azure-load-balancer-health-probe-request-path"=/healthz \
	  --wait --timeout 5m

prod-push: ## Build and push the app image to ACR (prod tag)
	az acr build \
	  --registry $(ACR_NAME) \
	  --image    $(IMAGE_NAME):$(IMAGE_TAG) \
	  --image    $(IMAGE_NAME):prod-$(IMAGE_TAG) \
	  app/

prod-deploy: ## Deploy app to prod AKS via kustomize
	sed -i "s|PLACEHOLDER_ACR|$(ACR_LOGIN_SERVER)|g" k8s/overlays/prod/kustomization.yaml || \
	  sed -i "" "s|PLACEHOLDER_ACR|$(ACR_LOGIN_SERVER)|g" k8s/overlays/prod/kustomization.yaml
	sed -i "s|newTag: .*|newTag: $(IMAGE_TAG)|" k8s/overlays/prod/kustomization.yaml || \
	  sed -i "" "s|newTag: .*|newTag: $(IMAGE_TAG)|" k8s/overlays/prod/kustomization.yaml
	kubectl apply -k k8s/overlays/prod
	kubectl rollout status deployment/contpoc-app -n contpoc --timeout=120s

prod-test: ## Print the prod ingress IP
	@echo "Prod ingress IP:"
	@kubectl get svc ingress-nginx-controller -n ingress-nginx \
	  --output jsonpath='{.status.loadBalancer.ingress[0].ip}'
	@echo

prod-all: shared-up prod-infra prod-ingress prod-push prod-deploy prod-test ## Full prod deploy (shared + infra + ingress + image + app)

prod-down: ## Destroy the prod environment
	$(TF_PROD) init -reconfigure
	$(TF_PROD) destroy -var-file=prod.tfvars -auto-approve

# ── Teardown ───────────────────────────────────────────────────────────────────
destroy-all: dev-down prod-down shared-down ## Destroy ALL environments (dev + prod + shared ACR)
	@echo "All environments destroyed.  Run 'bash scripts/destroy.sh all' to also delete the TF state backend."

# ── Terraform helpers ──────────────────────────────────────────────────────────
fmt: ## Run terraform fmt on all configs
	terraform fmt -recursive terraform/

validate: ## Run terraform validate on all root configs
	$(TF_SHARED) init -backend=false && $(TF_SHARED) validate
	$(TF_DEV)    init -backend=false && $(TF_DEV)    validate
	$(TF_PROD)   init -backend=false && $(TF_PROD)   validate
