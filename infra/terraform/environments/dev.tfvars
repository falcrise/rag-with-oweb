# --- file: infra/terraform/environments/dev.tfvars ---
# [Env: Dev] Override defaults for development environment.
# Smaller node counts and cheaper SKUs to reduce cost.

location    = "eastus"
environment = "dev"
project     = "ragplatform"

# Networking
vnet_address_space  = "10.0.0.0/16"
aks_subnet_cidr     = "10.0.0.0/22"
pe_subnet_cidr      = "10.0.4.0/24"
jumpbox_subnet_cidr = "10.0.5.0/28"
aks_service_cidr    = "10.100.0.0/16"
aks_dns_service_ip  = "10.100.0.10"

# AKS
aks_system_node_count = 2
aks_system_vm_size    = "Standard_D4s_v3"
aks_user_node_count   = 2
aks_user_vm_size      = "Standard_D4s_v3"
aks_user_min_count    = 1
aks_user_max_count    = 4

# Storage
storage_replication = "LRS"

# Key Vault
kv_soft_delete_retention_days = 7

# Tags
tags = {
  cost-center = "engineering"
  team        = "platform"
}
