# --- file: infra/terraform/modules/storage/main.tf ---
# [Storage] ADLS Gen2 storage with hierarchical namespace, private endpoints,
# zero public access. Used for PDF ingestion and RAG document store.

resource "azurerm_storage_account" "main" {
  name                     = "st${replace(var.name_prefix, "-", "")}${var.suffix}"
  resource_group_name      = var.resource_group_name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = var.replication_type
  account_kind             = "StorageV2"

  # ADLS Gen2 - hierarchical namespace
  is_hns_enabled = true

  # Private by default
  public_network_access_enabled   = false
  allow_nested_items_to_be_public = false

  min_tls_version = "TLS1_2"

  blob_properties {
    versioning_enabled       = true
    change_feed_enabled      = true
    last_access_time_enabled = true

    delete_retention_policy {
      days = 14
    }

    container_delete_retention_policy {
      days = 14
    }
  }

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}

# ── Containers ────────────────────────────────────────────────────────────────
resource "azurerm_storage_container" "documents" {
  name                  = "documents"
  storage_account_name  = azurerm_storage_account.main.name
  container_access_type = "private"
}

resource "azurerm_storage_container" "processed" {
  name                  = "processed"
  storage_account_name  = azurerm_storage_account.main.name
  container_access_type = "private"
}

# ── Blob Private Endpoint ─────────────────────────────────────────────────────
resource "azurerm_private_endpoint" "blob" {
  name                = "pe-blob-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.pe_subnet_id

  private_service_connection {
    name                           = "psc-blob-${var.name_prefix}"
    private_connection_resource_id = azurerm_storage_account.main.id
    subresource_names              = ["blob"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "blob-dns-group"
    private_dns_zone_ids = [var.private_dns_zone_ids[0]]  # blob zone
  }

  tags = var.tags
}

# ── DFS Private Endpoint ──────────────────────────────────────────────────────
resource "azurerm_private_endpoint" "dfs" {
  name                = "pe-dfs-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.pe_subnet_id

  private_service_connection {
    name                           = "psc-dfs-${var.name_prefix}"
    private_connection_resource_id = azurerm_storage_account.main.id
    subresource_names              = ["dfs"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "dfs-dns-group"
    private_dns_zone_ids = [var.private_dns_zone_ids[1]]  # dfs zone
  }

  tags = var.tags
}
