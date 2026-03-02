# --- file: infra/terraform/modules/storage/outputs.tf ---
output "account_name"        { value = azurerm_storage_account.main.name }
output "account_id"          { value = azurerm_storage_account.main.id }
output "primary_blob_endpoint" { value = azurerm_storage_account.main.primary_blob_endpoint }
output "documents_container" { value = azurerm_storage_container.documents.name }
output "processed_container" { value = azurerm_storage_container.processed.name }

output "private_endpoint_ip" {
  description = "Private IP of the blob private endpoint NIC."
  value       = azurerm_private_endpoint.blob.private_service_connection[0].private_ip_address
}
