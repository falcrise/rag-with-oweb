# --- file: infra/terraform/modules/keyvault/variables.tf ---
variable "resource_group_name"        { type = string }
variable "location"                   { type = string }
variable "name_prefix"                { type = string }
variable "suffix"                     { type = string }
variable "sku_name"                   { type = string; default = "standard" }
variable "soft_delete_retention_days" { type = number; default = 30 }
variable "pe_subnet_id"               { type = string }
variable "vnet_id"                    { type = string }
variable "private_dns_zone_id"        { type = string }
variable "aks_kubelet_identity_id"    { type = string }
variable "tags"                       { type = map(string); default = {} }
