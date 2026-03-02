# --- file: infra/terraform/modules/monitoring/variables.tf ---
variable "resource_group_name" { type = string }
variable "location"            { type = string }
variable "name_prefix"         { type = string }
variable "retention_in_days"   { type = number; default = 30 }
variable "tags"                { type = map(string); default = {} }
