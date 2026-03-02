# --- file: infra/terraform/backend.tf ---
# [Backend] Remote state in Azure Blob Storage.
# Run scripts/bootstrap_state.sh first to create the container.
# Replace placeholder values, or export ARM_* env vars and partial backend config.

terraform {
  backend "azurerm" {
    resource_group_name  = "rg-tfstate"           # Created by bootstrap_state.sh
    storage_account_name = "stgtfstate0000"        # Set via TF_BACKEND_STORAGE_ACCOUNT env var or hardcode
    container_name       = "tfstate"
    key                  = "ragplatform/terraform.tfstate"
    use_oidc             = true                    # Use OIDC (no storage key needed when workflow uses OIDC)
  }
}

# NOTE: For GitHub Actions, pass -backend-config flags at init time:
#   terraform init \
#     -backend-config="storage_account_name=$TF_BACKEND_STORAGE_ACCOUNT" \
#     -backend-config="resource_group_name=$TF_BACKEND_RG"
