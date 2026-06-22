# Azure Containerisation POC

A complete proof-of-concept demonstrating the full container lifecycle on Microsoft Azure:
write → containerise → push to ACR → run on AKS — across isolated `dev` and `prod` environments,
all provisioned with Terraform.

---

## Architecture

```
┌──────────────────────────────────────────────────────────────────────┐
│  Azure Subscription  04b58b90-f35c-4d04-a623-aa43bf93ff11           │
│                                                                      │
│  ┌─────────────────────────┐   ┌──────────────────────────────────┐ │
│  │  rg-contpoc-shared-eus  │   │  rg-contpoc-tfstate              │ │
│  │  ┌───────────────────┐  │   │  Storage Account (TF state)      │ │
│  │  │  ACR (Standard)   │  │   │  stcontpoc04b58b90               │ │
│  │  │  acrcontpoc…      │  │   └──────────────────────────────────┘ │
│  │  └───────────────────┘  │                                        │
│  └─────────────────────────┘                                        │
│                                                                      │
│  ┌───────────────────────────────┐  ┌───────────────────────────┐  │
│  │  rg-contpoc-dev-eus           │  │  rg-contpoc-prod-eus      │  │
│  │  VNet  10.10.0.0/16           │  │  VNet  10.20.0.0/16       │  │
│  │  AKS subnet  10.10.0.0/22     │  │  AKS subnet 10.20.0.0/22  │  │
│  │  AKS  (2 × D2s_v3)           │  │  AKS  (3 × D4s_v3)        │  │
│  │  NGINX Ingress → contpoc-app  │  │  NGINX Ingress → contpoc  │  │
│  └───────────────────────────────┘  └───────────────────────────┘  │
└──────────────────────────────────────────────────────────────────────┘
```

### Key design decisions

| Decision | Choice | Trade-off |
|---|---|---|
| **ACR per env vs shared** | Shared ACR | Simpler, cheaper for a POC. Separate ACRs give full blast-radius isolation in production. |
| **AKS networking** | Azure CNI | Pods get real VNet IPs — better for production-grade networking and NSG-level pod policies. |
| **Cluster identity** | User-assigned managed identity | Lets us grant Network Contributor on the subnet *before* creating the cluster (no chicken-and-egg). |
| **Kubelet identity** | Auto-created by AKS | Gets AcrPull on the shared ACR — zero secrets required for image pulls. |
| **Ingress** | NGINX ingress controller (Helm) | Standard, well-supported, maps to a single Azure Load Balancer per cluster. |
| **Kubernetes manifests** | Kustomize (base + overlays) | Base defines the canonical spec; per-env overlays patch only what differs (replicas, env var, resource limits). |

---

## Repository structure

```
.
├── app/
│   ├── app.py                   # Flask app (name + version + environment)
│   ├── requirements.txt
│   ├── Dockerfile               # Multi-stage, runs as non-root
│   └── docker-compose.yml       # Local dev
│
├── k8s/
│   ├── base/                    # Namespace, Deployment, Service, Ingress
│   └── overlays/
│       ├── dev/                 # 2 replicas, ENVIRONMENT=dev, lighter resources
│       └── prod/                # 3 replicas, ENVIRONMENT=prod, heavier resources
│
├── terraform/
│   ├── modules/
│   │   ├── network/             # VNet, AKS subnet, NSG
│   │   ├── acr/                 # Azure Container Registry
│   │   └── aks/                 # AKS cluster + role assignments
│   └── envs/
│       ├── shared/              # Shared ACR (apply first)
│       ├── dev/                 # Dev VNet + AKS
│       └── prod/                # Prod VNet + AKS
│
├── scripts/
│   ├── bootstrap-backend.sh     # Create TF state storage (run once)
│   ├── deploy.sh                # End-to-end deploy for one env
│   └── destroy.sh               # Tear down one env or all
│
├── Makefile                     # Convenience wrapper around all scripts
└── README.md
```

---

## Prerequisites

| Tool | Min version | Install |
|---|---|---|
| `az` CLI | 2.55 | https://learn.microsoft.com/cli/azure/install-azure-cli |
| `terraform` | 1.5 | https://developer.hashicorp.com/terraform/downloads |
| `kubectl` | 1.28 | https://kubernetes.io/docs/tasks/tools/ |
| `docker` | 24 | https://docs.docker.com/get-docker/ |
| `helm` | 3.13 | https://helm.sh/docs/intro/install/ |

**Azure permissions required on subscription `04b58b90-...`:**

- `Contributor` — create resources
- `User Access Administrator` — assign AcrPull and Network Contributor roles
- (Or simply `Owner`, which covers both)

---

## Step-by-step guide

### 0. Log in to Azure

```bash
az login
az account set --subscription "04b58b90-f35c-4d04-a623-aa43bf93ff11"
```

> **This is the only command you must run yourself.**  Everything else is driven by Make or scripts.

---

### 1. Run locally (smoke-test the app)

```bash
make local-up
# → http://localhost:5000
```

You should see a page showing `contpoc-app · Version 1.0.0 · Environment: local`.
Stop it with `make local-down`.

---

### 2. Bootstrap the Terraform state backend (run once)

```bash
make bootstrap
```

Creates:
- Resource group `rg-contpoc-tfstate`
- Storage account `stcontpoc04b58b90` (Standard LRS, TLS 1.2, no public blob access)
- Blob container `tfstate`

State files per environment:
- `tfstate/shared/terraform.tfstate`
- `tfstate/dev/terraform.tfstate`
- `tfstate/prod/terraform.tfstate`

---

### 3. Provision shared ACR

```bash
make shared-up
```

Creates `rg-contpoc-shared-eus` and `acrcontpoc04b58b90` (Standard SKU, admin disabled).

---

### 4. Deploy to dev

```bash
make dev-all
```

This runs four steps in sequence:

| Step | What it does |
|---|---|
| `dev-infra` | `terraform apply` for dev (VNet + NSG + AKS), then `az aks get-credentials` |
| `dev-ingress` | Installs NGINX ingress controller via Helm |
| `dev-push` | `az acr build app/` → pushes `contpoc-app:latest` and `contpoc-app:dev-latest` |
| `dev-deploy` | `kubectl apply -k k8s/overlays/dev` → 2 replicas, `ENVIRONMENT=dev` |

At the end, you will see the public IP:

```
  App URL: http://<INGRESS-IP>/
  Health : http://<INGRESS-IP>/health
```

Open the URL in a browser — the badge should read **dev** in amber.

You can also run each step individually, e.g. to push a specific tag:

```bash
make dev-push IMAGE_TAG=v1.2.3
make dev-deploy IMAGE_TAG=v1.2.3
```

---

### 5. Deploy to prod

```bash
make prod-all
```

Same steps, different values:

- VNet `10.20.0.0/16` (isolated from dev's `10.10.0.0/16`)
- 3 nodes on `Standard_D4s_v3`
- 3 pod replicas, `ENVIRONMENT=prod`, higher resource limits
- Badge reads **prod** in green

---

### 6. Alternative: image build with plain docker + docker push

`az acr build` uploads your build context to ACR and builds in the cloud.
If you prefer a local build:

```bash
# 1. Log in to ACR
az acr login --name acrcontpoc04b58b90

# 2. Build locally
docker build -t acrcontpoc04b58b90.azurecr.io/contpoc-app:latest app/

# 3. Push
docker push acrcontpoc04b58b90.azurecr.io/contpoc-app:latest
```

`az acr build` is preferred for CI pipelines because it requires no local Docker daemon and uses ACR's managed compute.

---

### 7. Verify the deployment

```bash
# Check pods
kubectl get pods -n contpoc

# Check ingress
kubectl get ingress -n contpoc

# Check the NGINX load balancer IP
kubectl get svc -n ingress-nginx

# View app logs
kubectl logs -n contpoc -l app.kubernetes.io/name=contpoc-app

# Health endpoint
curl http://<INGRESS-IP>/health
# → {"status":"healthy","app":"contpoc-app","version":"1.0.0"}
```

---

## Teardown

Remove one environment:

```bash
make dev-down    # destroy dev AKS + VNet
make prod-down   # destroy prod AKS + VNet
```

Remove everything including the shared ACR:

```bash
make destroy-all
```

To also delete the Terraform state backend (permanent, cannot be undone):

```bash
bash scripts/destroy.sh all
# — prompts for confirmation before deleting the storage account
```

---

## Terraform module reference

### `modules/network`

| Variable | Default | Description |
|---|---|---|
| `vnet_name` | — | VNet name |
| `vnet_address_space` | — | e.g. `10.10.0.0/16` |
| `aks_subnet_cidr` | — | e.g. `10.10.0.0/22` |
| `location` | — | Azure region |
| `resource_group_name` | — | Target resource group |
| `environment` | — | `dev` or `prod` |
| `tags` | `{}` | Resource tags |

### `modules/acr`

| Variable | Default | Description |
|---|---|---|
| `acr_name` | — | Globally unique, 5-50 lowercase alphanumeric |
| `sku` | `Standard` | `Basic`, `Standard`, or `Premium` |
| `location` | — | Azure region |
| `resource_group_name` | — | Target resource group |

### `modules/aks`

| Variable | Default | Description |
|---|---|---|
| `cluster_name` | — | AKS cluster name |
| `dns_prefix` | — | API server FQDN prefix |
| `kubernetes_version` | `1.30` | Run `az aks get-versions -l eastus` for options |
| `node_count` | `2` | Nodes in default pool |
| `vm_size` | `Standard_D2s_v3` | Node VM SKU |
| `aks_subnet_id` | — | Subnet resource ID (from network module) |
| `acr_id` | — | ACR resource ID (from shared remote state) |
| `service_cidr` | `172.16.0.0/16` | Must not overlap with any VNet |
| `dns_service_ip` | `172.16.0.10` | Within `service_cidr` |

---

## Resource naming convention

| Resource type | Pattern | Example |
|---|---|---|
| Resource group | `rg-{project}-{env}-{region}` | `rg-contpoc-dev-eus` |
| VNet | `vnet-{project}-{env}` | `vnet-contpoc-dev` |
| AKS subnet | `snet-aks-{env}` | `snet-aks-dev` |
| NSG | `nsg-aks-{env}` | `nsg-aks-dev` |
| AKS cluster | `aks-{project}-{env}` | `aks-contpoc-dev` |
| Managed identity | `id-aks-{env}` | `id-aks-dev` |
| ACR | `acr{project}{sub-prefix}` | `acrcontpoc04b58b90` |
| TF state SA | `st{project}{sub-prefix}` | `stcontpoc04b58b90` |

All resources are tagged:

```hcl
{
  project     = "contpoc"
  environment = "dev" | "prod" | "shared"
  managed_by  = "terraform"
}
```

---

## Troubleshooting

**`Error: A resource with the ID ... already exists`**
State drift — run `terraform import` or `terraform refresh`.

**Ingress IP stays `<pending>` for more than 5 minutes**
Azure LB provisioning can be slow. Check events:
```bash
kubectl describe svc ingress-nginx-controller -n ingress-nginx
```

**`Error: AcrPull` role assignment fails**
Your account needs `User Access Administrator` or `Owner` on the subscription.

**`az acr build` fails with auth error**
```bash
az acr login --name acrcontpoc04b58b90
# Then retry the build
```

**Kubernetes version not available**
```bash
az aks get-versions --location eastus --output table
# Update kubernetes_version in dev.tfvars / prod.tfvars
```
