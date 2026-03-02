#!/usr/bin/env bash
# --- file: scripts/aks_get_credentials.sh ---
# [AKS Credentials] Fetches kubeconfig for the private AKS cluster.
# Must be run from inside the VNet (self-hosted runner, jumpbox, or VPN).
#
# Usage:
#   export AZURE_RESOURCE_GROUP="rg-ragplatform-dev"
#   export AKS_CLUSTER_NAME="aks-ragplatform-dev-abc123"
#   ./scripts/aks_get_credentials.sh
#
# Or derive names from Terraform output:
#   cd infra/terraform
#   export AZURE_RESOURCE_GROUP=$(terraform output -raw resource_group_name)
#   export AKS_CLUSTER_NAME=$(terraform output -raw aks_cluster_name)

set -euo pipefail

RESOURCE_GROUP="${AZURE_RESOURCE_GROUP:?'Set AZURE_RESOURCE_GROUP env var'}"
CLUSTER_NAME="${AKS_CLUSTER_NAME:?'Set AKS_CLUSTER_NAME env var'}"
KUBECONFIG_PATH="${KUBECONFIG_PATH:-$HOME/.kube/config}"

echo "==> Fetching AKS credentials"
echo "    Resource Group : $RESOURCE_GROUP"
echo "    Cluster Name   : $CLUSTER_NAME"
echo "    Output File    : $KUBECONFIG_PATH"
echo ""

# Private cluster: the API server is only reachable from inside the VNet.
# This command will fail if not run from an in-VNet machine.
az aks get-credentials \
  --resource-group "$RESOURCE_GROUP" \
  --name "$CLUSTER_NAME" \
  --overwrite-existing \
  --file "$KUBECONFIG_PATH"

echo "[OK] kubeconfig written to $KUBECONFIG_PATH"

# ── Verify connectivity ───────────────────────────────────────────────────────
echo ""
echo "==> Verifying cluster access..."
kubectl cluster-info
kubectl get nodes -o wide
