# --- file: infra/terraform/modules/networking/outputs.tf ---
output "vnet_id"            { value = azurerm_virtual_network.main.id }
output "vnet_name"          { value = azurerm_virtual_network.main.name }
output "aks_subnet_id"      { value = azurerm_subnet.aks.id }
output "pe_subnet_id"       { value = azurerm_subnet.private_endpoints.id }
output "jumpbox_subnet_id"  { value = azurerm_subnet.jumpbox.id }

output "storage_private_dns_zone_ids" {
  value = [
    azurerm_private_dns_zone.blob.id,
    azurerm_private_dns_zone.dfs.id,
  ]
}

output "kv_private_dns_zone_id" {
  value = azurerm_private_dns_zone.keyvault.id
}

output "acr_private_dns_zone_id" {
  value = azurerm_private_dns_zone.acr.id
}

output "aks_private_dns_zone_id" {
  value = azurerm_private_dns_zone.aks.id
}
