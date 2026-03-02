# --- file: infra/terraform/modules/aks/main.tf ---
# [AKS] Private cluster with OIDC issuer, Workload Identity, Azure CNI, autoscaler.

resource "azurerm_kubernetes_cluster" "main" {
  name                    = "aks-${var.name_prefix}-${var.suffix}"
  location                = var.location
  resource_group_name     = var.resource_group_name
  dns_prefix              = "${var.name_prefix}-${var.suffix}"
  kubernetes_version      = var.kubernetes_version
  private_cluster_enabled = true   # No public API server
  sku_tier                = "Standard"

  # ── Managed identity (system-assigned) ──────────────────────────────────────
  identity {
    type = "SystemAssigned"
  }

  # ── System node pool ─────────────────────────────────────────────────────────
  default_node_pool {
    name                 = "system"
    node_count           = var.system_node_count
    vm_size              = var.system_vm_size
    vnet_subnet_id       = var.aks_subnet_id
    os_disk_type         = "Managed"
    os_disk_size_gb      = 128
    type                 = "VirtualMachineScaleSets"
    only_critical_addons_enabled = true          # Taint system pool for system workloads

    upgrade_settings {
      drain_timeout_in_minutes      = 0
      max_surge                     = "10%"
      node_soak_duration_in_minutes = 0
    }
  }

  # ── Networking ────────────────────────────────────────────────────────────────
  network_profile {
    network_plugin    = "azure"            # Azure CNI (full VNet integration)
    network_policy    = "azure"
    service_cidr      = var.aks_service_cidr
    dns_service_ip    = var.aks_dns_service_ip
    outbound_type     = "loadBalancer"
  }

  # ── OIDC + Workload Identity ──────────────────────────────────────────────────
  oidc_issuer_enabled       = true
  workload_identity_enabled = true

  # ── Azure Monitor ─────────────────────────────────────────────────────────────
  oms_agent {
    log_analytics_workspace_id = var.log_analytics_id
  }

  # ── Azure Policy Add-on (optional hardening) ──────────────────────────────────
  azure_policy_enabled = true

  # ── Key Vault Secrets Provider ────────────────────────────────────────────────
  key_vault_secrets_provider {
    secret_rotation_enabled = true
  }

  auto_upgrade_channel    = "stable"
  node_os_upgrade_channel = "NodeImage"

  tags = var.tags

  lifecycle {
    ignore_changes = [
      default_node_pool[0].node_count,  # Managed by autoscaler
      kubernetes_version,               # Managed by upgrade channel
    ]
  }
}

# ── Workload node pool ────────────────────────────────────────────────────────
resource "azurerm_kubernetes_cluster_node_pool" "workload" {
  name                  = "workload"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.main.id
  vm_size               = var.user_vm_size
  node_count            = var.user_node_count
  min_count             = var.user_min_count
  max_count             = var.user_max_count
  enable_auto_scaling   = true
  vnet_subnet_id        = var.aks_subnet_id
  os_disk_type          = "Managed"
  os_disk_size_gb       = 256
  mode                  = "User"
  node_labels = {
    "workload-type" = "general"
  }

  upgrade_settings {
    drain_timeout_in_minutes      = 0
    max_surge                     = "33%"
    node_soak_duration_in_minutes = 0
  }

  tags = var.tags
}

# ── ACR pull role assignment ──────────────────────────────────────────────────
resource "azurerm_role_assignment" "acr_pull" {
  principal_id                     = azurerm_kubernetes_cluster.main.kubelet_identity[0].object_id
  role_definition_name             = "AcrPull"
  scope                            = var.acr_id
  skip_service_principal_aad_check = true
}
