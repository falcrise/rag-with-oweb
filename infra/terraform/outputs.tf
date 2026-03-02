# --- file: infra/terraform/outputs.tf ---
# [Outputs] Expose key resource identifiers and endpoints.

output "resource_group_name" {
  description = "Primary resource group."
  value       = azurerm_resource_group.main.name
}

output "resource_group_location" {
  description = "Resource group location."
  value       = azurerm_resource_group.main.location
}

output "vnet_id" {
  description = "VNet ID."
  value       = module.networking.vnet_id
}

output "aks_cluster_name" {
  description = "AKS cluster resource name."
  value       = module.aks.cluster_name
}

output "aks_cluster_id" {
  description = "AKS cluster resource ID."
  value       = module.aks.cluster_id
}

output "aks_node_resource_group" {
  description = "AKS managed node resource group."
  value       = module.aks.node_resource_group
}

output "aks_oidc_issuer_url" {
  description = "AKS OIDC issuer URL (for Workload Identity)."
  value       = module.aks.oidc_issuer_url
}

output "acr_login_server" {
  description = "ACR login server FQDN."
  value       = module.acr.login_server
}

output "acr_id" {
  description = "ACR resource ID."
  value       = module.acr.acr_id
}

output "storage_account_name" {
  description = "ADLS Gen2 storage account name."
  value       = module.storage.account_name
}

output "storage_account_id" {
  description = "Storage account resource ID."
  value       = module.storage.account_id
}

output "storage_private_endpoint_ip" {
  description = "Private IP of the blob private endpoint."
  value       = module.storage.private_endpoint_ip
}

output "keyvault_name" {
  description = "Key Vault resource name."
  value       = module.keyvault.vault_name
}

output "keyvault_uri" {
  description = "Key Vault URI."
  value       = module.keyvault.vault_uri
}

output "log_analytics_workspace_id" {
  description = "Log Analytics workspace resource ID."
  value       = module.monitoring.workspace_id
}

output "get_credentials_command" {
  description = "Command to retrieve kubeconfig (run from inside VNet or via jumpbox)."
  value       = "az aks get-credentials --resource-group ${azurerm_resource_group.main.name} --name ${module.aks.cluster_name} --overwrite-existing"
}
