# --- file: infra/terraform/modules/acr/main.tf ---
# [ACR] Azure Container Registry Premium with Private Link.

resource "azurerm_container_registry" "main" {
  name                          = "acr${replace(var.name_prefix, "-", "")}${var.suffix}"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  sku                           = var.sku   # Must be Premium for private link
  admin_enabled                 = false     # Use managed identity / RBAC
  public_network_access_enabled = false

  tags = var.tags
}

# ── Private Endpoint ──────────────────────────────────────────────────────────
resource "azurerm_private_endpoint" "acr" {
  name                = "pe-acr-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.pe_subnet_id

  private_service_connection {
    name                           = "psc-acr-${var.name_prefix}"
    private_connection_resource_id = azurerm_container_registry.main.id
    subresource_names              = ["registry"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "acr-dns-group"
    private_dns_zone_ids = [var.acr_private_dns_zone_id]
  }

  tags = var.tags
}
