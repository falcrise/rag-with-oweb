# --- file: infra/terraform/modules/acr/variables.tf ---
variable "resource_group_name"    { type = string }
variable "location"               { type = string }
variable "name_prefix"            { type = string }
variable "suffix"                 { type = string }
variable "sku"                    { type = string; default = "Premium" }
variable "pe_subnet_id"           { type = string }
variable "vnet_id"                { type = string }
variable "acr_private_dns_zone_id" { type = string; default = "" }
variable "tags"                   { type = map(string); default = {} }
