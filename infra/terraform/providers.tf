# --- file: infra/terraform/providers.tf ---
# [Providers] Configure azurerm with Workload Identity / OIDC support

provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = true
    }
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
  # Credentials come from AZURE_CLIENT_ID, AZURE_TENANT_ID, AZURE_SUBSCRIPTION_ID
  # env vars (set by GitHub Actions OIDC workflow). No static secrets needed.
  use_oidc = true
}

provider "azuread" {
  # Same OIDC env vars are picked up automatically.
}

provider "random" {}

# AKS-backed providers are configured after the cluster exists.
# They're wired via locals in main.tf so plan/apply is one-shot.
provider "helm" {
  kubernetes {
    host                   = module.aks.kube_config.host
    client_certificate     = base64decode(module.aks.kube_config.client_certificate)
    client_key             = base64decode(module.aks.kube_config.client_key)
    cluster_ca_certificate = base64decode(module.aks.kube_config.cluster_ca_certificate)
  }
}

provider "kubernetes" {
  host                   = module.aks.kube_config.host
  client_certificate     = base64decode(module.aks.kube_config.client_certificate)
  client_key             = base64decode(module.aks.kube_config.client_key)
  cluster_ca_certificate = base64decode(module.aks.kube_config.cluster_ca_certificate)
}
