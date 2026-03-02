# --- file: infra/terraform/variables.tf ---
# [Variables] All configurable inputs with sane defaults

variable "location" {
  description = "Azure region for all resources."
  type        = string
  default     = "eastus"
}

variable "environment" {
  description = "Environment tag (dev, staging, prod)."
  type        = string
  default     = "dev"
}

variable "project" {
  description = "Short project/product name used in resource naming."
  type        = string
  default     = "ragplatform"
}

variable "resource_group_name" {
  description = "Primary resource group name. Derived automatically if left empty."
  type        = string
  default     = ""
}

# ── Networking ──────────────────────────────────────────────────────────────
variable "vnet_address_space" {
  description = "VNet CIDR block."
  type        = string
  default     = "10.0.0.0/16"
}

variable "aks_subnet_cidr" {
  description = "Subnet CIDR for AKS node pool."
  type        = string
  default     = "10.0.0.0/22"
}

variable "pe_subnet_cidr" {
  description = "Subnet CIDR for Private Endpoints."
  type        = string
  default     = "10.0.4.0/24"
}

variable "jumpbox_subnet_cidr" {
  description = "Subnet CIDR for optional jumpbox VM."
  type        = string
  default     = "10.0.5.0/28"
}

variable "aks_service_cidr" {
  description = "CIDR for Kubernetes services (must not overlap VNet)."
  type        = string
  default     = "10.100.0.0/16"
}

variable "aks_dns_service_ip" {
  description = "IP within service_cidr for CoreDNS."
  type        = string
  default     = "10.100.0.10"
}

# ── AKS ─────────────────────────────────────────────────────────────────────
variable "aks_kubernetes_version" {
  description = "Kubernetes version for AKS. null = latest stable."
  type        = string
  default     = null
}

variable "aks_system_node_count" {
  description = "Initial node count for the system node pool."
  type        = number
  default     = 2
}

variable "aks_system_vm_size" {
  description = "VM size for system node pool."
  type        = string
  default     = "Standard_D4s_v3"
}

variable "aks_user_node_count" {
  description = "Initial node count for the user (workload) node pool."
  type        = number
  default     = 3
}

variable "aks_user_vm_size" {
  description = "VM size for workload node pool (CPU-only; no GPU needed)."
  type        = string
  default     = "Standard_D8s_v3"
}

variable "aks_user_min_count" {
  description = "Minimum nodes for workload pool autoscaler."
  type        = number
  default     = 2
}

variable "aks_user_max_count" {
  description = "Maximum nodes for workload pool autoscaler."
  type        = number
  default     = 6
}

# ── ACR ─────────────────────────────────────────────────────────────────────
variable "acr_sku" {
  description = "ACR SKU. Premium required for Private Link."
  type        = string
  default     = "Premium"
}

# ── Storage ──────────────────────────────────────────────────────────────────
variable "storage_replication" {
  description = "Storage replication type (LRS, ZRS, GRS, ...)."
  type        = string
  default     = "LRS"
}

# ── Key Vault ────────────────────────────────────────────────────────────────
variable "kv_sku" {
  description = "Key Vault SKU: standard or premium."
  type        = string
  default     = "standard"
}

variable "kv_soft_delete_retention_days" {
  description = "Soft-delete retention in days (7–90)."
  type        = number
  default     = 30
}

# ── Log Analytics ────────────────────────────────────────────────────────────
variable "log_analytics_retention_days" {
  description = "Retention in days for Log Analytics workspace."
  type        = number
  default     = 30
}

# ── Tags ─────────────────────────────────────────────────────────────────────
variable "tags" {
  description = "Additional tags applied to every resource."
  type        = map(string)
  default     = {}
}
