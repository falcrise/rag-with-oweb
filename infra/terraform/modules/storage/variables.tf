# --- file: infra/terraform/modules/storage/variables.tf ---
variable "resource_group_name"    { type = string }
variable "location"               { type = string }
variable "name_prefix"            { type = string }
variable "suffix"                 { type = string }
variable "replication_type"       { type = string; default = "LRS" }
variable "pe_subnet_id"           { type = string }
variable "vnet_id"                { type = string }
variable "private_dns_zone_ids"   { type = list(string) }
variable "tags"                   { type = map(string); default = {} }
