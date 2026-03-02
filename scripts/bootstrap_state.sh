#!/usr/bin/env bash
# --- file: scripts/bootstrap_state.sh ---
# [Bootstrap] Idempotent: creates the Azure Storage Account + container used
# for Terraform remote state. Safe to run multiple times.
#
# Usage:
#   export AZURE_SUBSCRIPTION_ID="<your-sub-id>"
#   export TF_BACKEND_RG="rg-tfstate"
#   export TF_BACKEND_LOCATION="eastus"
#   export TF_BACKEND_STORAGE_ACCOUNT="stgtfstate$(openssl rand -hex 3)"
#   ./scripts/bootstrap_state.sh
#
# Required: az CLI logged in with sufficient permissions.

set -euo pipefail

# ── Config (sourced from env or defaults) ────────────────────────────────────
RG="${TF_BACKEND_RG:-rg-tfstate}"
LOCATION="${TF_BACKEND_LOCATION:-eastus}"
STORAGE_ACCOUNT="${TF_BACKEND_STORAGE_ACCOUNT:?'Set TF_BACKEND_STORAGE_ACCOUNT env var'}"
CONTAINER="${TF_BACKEND_CONTAINER:-tfstate}"
TF_STATE_KEY="${TF_STATE_KEY:-ragplatform/terraform.tfstate}"

echo "==> Bootstrapping Terraform remote state"
echo "    Resource Group  : $RG"
echo "    Location        : $LOCATION"
echo "    Storage Account : $STORAGE_ACCOUNT"
echo "    Container       : $CONTAINER"
echo ""

# ── Set subscription ─────────────────────────────────────────────────────────
if [[ -n "${AZURE_SUBSCRIPTION_ID:-}" ]]; then
  az account set --subscription "$AZURE_SUBSCRIPTION_ID"
fi

# ── Resource Group (idempotent) ───────────────────────────────────────────────
if az group show --name "$RG" &>/dev/null; then
  echo "[SKIP] Resource group '$RG' already exists."
else
  echo "[CREATE] Resource group '$RG'..."
  az group create \
    --name "$RG" \
    --location "$LOCATION" \
    --tags "managed_by=bootstrap_script" "purpose=terraform-state"
fi

# ── Storage Account (idempotent) ──────────────────────────────────────────────
if az storage account show --name "$STORAGE_ACCOUNT" --resource-group "$RG" &>/dev/null; then
  echo "[SKIP] Storage account '$STORAGE_ACCOUNT' already exists."
else
  echo "[CREATE] Storage account '$STORAGE_ACCOUNT'..."
  az storage account create \
    --name "$STORAGE_ACCOUNT" \
    --resource-group "$RG" \
    --location "$LOCATION" \
    --sku Standard_LRS \
    --kind StorageV2 \
    --min-tls-version TLS1_2 \
    --allow-blob-public-access false \
    --https-only true \
    --tags "managed_by=bootstrap_script" "purpose=terraform-state"
fi

# ── Blob versioning (soft delete for state protection) ────────────────────────
az storage account blob-service-properties update \
  --account-name "$STORAGE_ACCOUNT" \
  --enable-versioning true \
  --enable-delete-retention true \
  --delete-retention-days 30 \
  --output none

echo "[OK] Blob versioning and soft-delete configured."

# ── Container (idempotent) ────────────────────────────────────────────────────
ACCOUNT_KEY=$(az storage account keys list \
  --account-name "$STORAGE_ACCOUNT" \
  --resource-group "$RG" \
  --query '[0].value' \
  --output tsv)

if az storage container show \
    --name "$CONTAINER" \
    --account-name "$STORAGE_ACCOUNT" \
    --account-key "$ACCOUNT_KEY" &>/dev/null; then
  echo "[SKIP] Container '$CONTAINER' already exists."
else
  echo "[CREATE] Container '$CONTAINER'..."
  az storage container create \
    --name "$CONTAINER" \
    --account-name "$STORAGE_ACCOUNT" \
    --account-key "$ACCOUNT_KEY"
fi

# ── Output terraform backend config hint ─────────────────────────────────────
echo ""
echo "==> Bootstrap complete. Add these to your environment for CI or .tfbackend file:"
echo ""
echo "  TF_BACKEND_RG=$RG"
echo "  TF_BACKEND_STORAGE_ACCOUNT=$STORAGE_ACCOUNT"
echo "  TF_BACKEND_CONTAINER=$CONTAINER"
echo ""
echo "  Or init with:"
echo "  terraform init \\"
echo "    -backend-config=\"resource_group_name=$RG\" \\"
echo "    -backend-config=\"storage_account_name=$STORAGE_ACCOUNT\" \\"
echo "    -backend-config=\"container_name=$CONTAINER\" \\"
echo "    -backend-config=\"key=$TF_STATE_KEY\""
