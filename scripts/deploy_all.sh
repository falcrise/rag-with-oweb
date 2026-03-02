#!/usr/bin/env bash
# --- file: scripts/deploy_all.sh ---
# [Deploy All] Full end-to-end bootstrap: TF state → Terraform apply → Helm deploy.
# Idempotent: safe to re-run.
#
# Prerequisites:
#   - az CLI logged in (or using OIDC env vars)
#   - terraform installed
#   - helm + kubectl installed
#   - Running from inside VNet OR VPN connected to VNet
#
# Required env vars:
#   TF_BACKEND_RG                  e.g. rg-tfstate
#   TF_BACKEND_STORAGE_ACCOUNT     e.g. stgtfstate1a2b3c
#   AZURE_SUBSCRIPTION_ID
#   ENVIRONMENT                    e.g. dev

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TF_DIR="$REPO_ROOT/infra/terraform"
SCRIPTS_DIR="$REPO_ROOT/scripts"

# ── Validate required env vars ────────────────────────────────────────────────
: "${TF_BACKEND_RG:?'Set TF_BACKEND_RG'}"
: "${TF_BACKEND_STORAGE_ACCOUNT:?'Set TF_BACKEND_STORAGE_ACCOUNT'}"
: "${AZURE_SUBSCRIPTION_ID:?'Set AZURE_SUBSCRIPTION_ID'}"
ENVIRONMENT="${ENVIRONMENT:-dev}"

echo "======================================================"
echo "  RAG Platform — Full Deploy"
echo "  Environment : $ENVIRONMENT"
echo "  Subscription: $AZURE_SUBSCRIPTION_ID"
echo "======================================================"
echo ""

# ── Step 1: Bootstrap TF state ────────────────────────────────────────────────
echo "--- Step 1/4: Bootstrap Terraform remote state ---"
bash "$SCRIPTS_DIR/bootstrap_state.sh"
echo ""

# ── Step 2: Terraform init ────────────────────────────────────────────────────
echo "--- Step 2/4: Terraform init ---"
cd "$TF_DIR"
terraform init \
  -backend-config="resource_group_name=$TF_BACKEND_RG" \
  -backend-config="storage_account_name=$TF_BACKEND_STORAGE_ACCOUNT" \
  -reconfigure
echo ""

# ── Step 3: Terraform apply ───────────────────────────────────────────────────
echo "--- Step 3/4: Terraform apply ---"
terraform apply \
  -var-file="environments/${ENVIRONMENT}.tfvars" \
  -auto-approve \
  -input=false

# Export outputs for subsequent steps
RESOURCE_GROUP=$(terraform output -raw resource_group_name)
AKS_CLUSTER_NAME=$(terraform output -raw aks_cluster_name)
export AZURE_RESOURCE_GROUP="$RESOURCE_GROUP"
export AKS_CLUSTER_NAME="$AKS_CLUSTER_NAME"
echo ""

# ── Step 4: Helm deploy ───────────────────────────────────────────────────────
echo "--- Step 4/4: Helm deploy ---"

# Get AKS credentials (must be inside VNet for private cluster)
bash "$SCRIPTS_DIR/aks_get_credentials.sh"

# Deploy all Helm releases
bash "$SCRIPTS_DIR/helm_deploy.sh" all

echo ""
echo "======================================================"
echo "  Deploy complete!"
echo "  AKS Cluster : $AKS_CLUSTER_NAME"
echo "  Resource Grp: $RESOURCE_GROUP"
echo ""
echo "  Useful commands:"
echo "    kubectl port-forward svc/openwebui 8080:8080 -n ai"
echo "    kubectl port-forward svc/qdrant     6333:6333 -n platform"
echo "    kubectl port-forward svc/rag-api    8000:8000 -n rag"
echo "======================================================"
