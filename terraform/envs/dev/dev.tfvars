subscription_id    = "04b58b90-f35c-4d04-a623-aa43bf93ff11"
location           = "eastus"
location_short     = "eus"
project            = "contpoc"
environment        = "dev"

# Networking — non-overlapping with prod (10.20.0.0/16)
vnet_address_space = "10.10.0.0/16"
aks_subnet_cidr    = "10.10.0.0/22"   # 1,022 IPs — supports up to ~34 nodes × 30 pods

# AKS
kubernetes_version = "1.30"
node_count         = 2
vm_size            = "Standard_D2s_v3"

# Kubernetes service network — does not overlap with VNet address spaces
service_cidr   = "172.16.0.0/16"
dns_service_ip = "172.16.0.10"
