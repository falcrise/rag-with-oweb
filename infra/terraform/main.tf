# --- file: infra/terraform/main.tf ---
# [Root] Orchestrates all child modules for the RAG Platform on Azure.
# Design principles:
#   - Private by default: no public IPs, private endpoints everywhere.
#   - Idempotent: re-applying is safe.
#   - OIDC-based auth (no long-lived credentials).

# ── Local helpers ────────────────────────────────────────────────────────────
locals {
  name_prefix = "${var.project}-${var.environment}"
  rg_name     = var.resource_group_name != "" ? var.resource_group_name : "rg-${local.name_prefix}"

  common_tags = merge(
    {
      project     = var.project
      environment = var.environment
      managed_by  = "terraform"
    },
    var.tags
  )
}

# ── Resource Group ────────────────────────────────────────────────────────────
resource "azurerm_resource_group" "main" {
  name     = local.rg_name
  location = var.location
  tags     = local.common_tags
}

# ── Random suffix for globally-unique names ───────────────────────────────────
resource "random_id" "suffix" {
  byte_length = 3
}

# ── Networking ────────────────────────────────────────────────────────────────
module "networking" {
  source = "./modules/networking"

  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  name_prefix         = local.name_prefix
  vnet_address_space  = var.vnet_address_space
  aks_subnet_cidr     = var.aks_subnet_cidr
  pe_subnet_cidr      = var.pe_subnet_cidr
  jumpbox_subnet_cidr = var.jumpbox_subnet_cidr
  tags                = local.common_tags
}

# ── Log Analytics ─────────────────────────────────────────────────────────────
module "monitoring" {
  source = "./modules/monitoring"

  resource_group_name    = azurerm_resource_group.main.name
  location               = azurerm_resource_group.main.location
  name_prefix            = local.name_prefix
  retention_in_days      = var.log_analytics_retention_days
  tags                   = local.common_tags
}

# ── AKS Private Cluster ───────────────────────────────────────────────────────
module "aks" {
  source = "./modules/aks"

  resource_group_name    = azurerm_resource_group.main.name
  location               = azurerm_resource_group.main.location
  name_prefix            = local.name_prefix
  suffix                 = random_id.suffix.hex
  kubernetes_version     = var.aks_kubernetes_version
  aks_subnet_id          = module.networking.aks_subnet_id
  log_analytics_id       = module.monitoring.workspace_id
  acr_id                 = module.acr.acr_id
  system_node_count      = var.aks_system_node_count
  system_vm_size         = var.aks_system_vm_size
  user_node_count        = var.aks_user_node_count
  user_vm_size           = var.aks_user_vm_size
  user_min_count         = var.aks_user_min_count
  user_max_count         = var.aks_user_max_count
  aks_service_cidr       = var.aks_service_cidr
  aks_dns_service_ip     = var.aks_dns_service_ip
  tags                   = local.common_tags
}

# ── Azure Container Registry ──────────────────────────────────────────────────
module "acr" {
  source = "./modules/acr"

  resource_group_name      = azurerm_resource_group.main.name
  location                 = azurerm_resource_group.main.location
  name_prefix              = local.name_prefix
  suffix                   = random_id.suffix.hex
  sku                      = var.acr_sku
  pe_subnet_id             = module.networking.pe_subnet_id
  vnet_id                  = module.networking.vnet_id
  acr_private_dns_zone_id  = module.networking.acr_private_dns_zone_id
  tags                     = local.common_tags
}

# ── Storage Account (ADLS Gen2) ───────────────────────────────────────────────
module "storage" {
  source = "./modules/storage"

  resource_group_name    = azurerm_resource_group.main.name
  location               = azurerm_resource_group.main.location
  name_prefix            = local.name_prefix
  suffix                 = random_id.suffix.hex
  replication_type       = var.storage_replication
  pe_subnet_id           = module.networking.pe_subnet_id
  vnet_id                = module.networking.vnet_id
  private_dns_zone_ids   = module.networking.storage_private_dns_zone_ids
  tags                   = local.common_tags
}

# ── Key Vault ─────────────────────────────────────────────────────────────────
module "keyvault" {
  source = "./modules/keyvault"

  resource_group_name         = azurerm_resource_group.main.name
  location                    = azurerm_resource_group.main.location
  name_prefix                 = local.name_prefix
  suffix                      = random_id.suffix.hex
  sku_name                    = var.kv_sku
  soft_delete_retention_days  = var.kv_soft_delete_retention_days
  pe_subnet_id                = module.networking.pe_subnet_id
  vnet_id                     = module.networking.vnet_id
  private_dns_zone_id         = module.networking.kv_private_dns_zone_id
  aks_kubelet_identity_id     = module.aks.kubelet_object_id
  tags                        = local.common_tags
}

# ── Kubernetes Namespaces ─────────────────────────────────────────────────────
resource "kubernetes_namespace" "platform" {
  metadata { name = "platform" }
  depends_on = [module.aks]
}

resource "kubernetes_namespace" "ai" {
  metadata { name = "ai" }
  depends_on = [module.aks]
}

resource "kubernetes_namespace" "rag" {
  metadata { name = "rag" }
  depends_on = [module.aks]
}
