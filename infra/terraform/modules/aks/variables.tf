# --- file: infra/terraform/modules/aks/variables.tf ---
variable "resource_group_name" { type = string }
variable "location"            { type = string }
variable "name_prefix"         { type = string }
variable "suffix"              { type = string }
variable "kubernetes_version"  { type = string; default = null }
variable "aks_subnet_id"       { type = string }
variable "log_analytics_id"    { type = string }
variable "acr_id"              { type = string }
variable "system_node_count"   { type = number; default = 2 }
variable "system_vm_size"      { type = string; default = "Standard_D4s_v3" }
variable "user_node_count"     { type = number; default = 3 }
variable "user_vm_size"        { type = string; default = "Standard_D8s_v3" }
variable "user_min_count"      { type = number; default = 2 }
variable "user_max_count"      { type = number; default = 6 }
variable "aks_service_cidr"    { type = string }
variable "aks_dns_service_ip"  { type = string }
variable "tags"                { type = map(string); default = {} }
