# --- file: infra/terraform/modules/networking/variables.tf ---
variable "resource_group_name" { type = string }
variable "location"            { type = string }
variable "name_prefix"         { type = string }
variable "vnet_address_space"  { type = string }
variable "aks_subnet_cidr"     { type = string }
variable "pe_subnet_cidr"      { type = string }
variable "jumpbox_subnet_cidr" { type = string }
variable "tags"                { type = map(string); default = {} }
