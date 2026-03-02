# --- file: infra/terraform/modules/acr/outputs.tf ---
output "acr_id"       { value = azurerm_container_registry.main.id }
output "login_server" { value = azurerm_container_registry.main.login_server }
output "acr_name"     { value = azurerm_container_registry.main.name }
