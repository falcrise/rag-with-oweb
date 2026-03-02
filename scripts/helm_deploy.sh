#!/usr/bin/env bash
# --- file: scripts/helm_deploy.sh ---
# [Helm Deploy] Installs/upgrades all Helm releases idempotently.
# Run from inside the VNet (self-hosted runner, jumpbox, or VPN).
#
# Usage:
#   ./scripts/helm_deploy.sh [all|qdrant|openwebui|ollama|rag-api]
#
# Defaults to 'all' if no argument provided.

set -euo pipefail

RELEASE="${1:-all}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HELM_DIR="$REPO_ROOT/k8s/helm"

# ── Namespaces ────────────────────────────────────────────────────────────────
ensure_namespace() {
  local ns="$1"
  if kubectl get namespace "$ns" &>/dev/null; then
    echo "[SKIP] Namespace '$ns' already exists."
  else
    echo "[CREATE] Namespace '$ns'..."
    kubectl create namespace "$ns"
  fi
}

echo "==> Ensuring namespaces exist..."
ensure_namespace platform
ensure_namespace ai
ensure_namespace rag

# ── Helm repos ────────────────────────────────────────────────────────────────
echo "==> Adding Helm repos..."
helm repo add qdrant https://qdrant.github.io/qdrant-helm 2>/dev/null || true
helm repo add open-webui https://helm.openwebui.com 2>/dev/null || true
helm repo update

# ── Deploy functions ──────────────────────────────────────────────────────────
deploy_qdrant() {
  echo "==> Deploying Qdrant..."
  helm upgrade --install qdrant qdrant/qdrant \
    --namespace platform \
    --values "$HELM_DIR/qdrant/values.yaml" \
    --wait \
    --timeout 10m \
    --atomic
  echo "[OK] Qdrant deployed."
}

deploy_openwebui() {
  echo "==> Deploying OpenWebUI..."

  # Create required secret if it doesn't exist
  if ! kubectl get secret openwebui-secrets -n ai &>/dev/null; then
    SECRET_KEY=$(openssl rand -hex 32)
    kubectl create secret generic openwebui-secrets \
      --namespace ai \
      --from-literal=secret-key="$SECRET_KEY"
    echo "[CREATE] openwebui-secrets secret created."
  else
    echo "[SKIP] openwebui-secrets already exists."
  fi

  helm upgrade --install openwebui open-webui/open-webui \
    --namespace ai \
    --values "$HELM_DIR/openwebui/values.yaml" \
    --wait \
    --timeout 10m \
    --atomic
  echo "[OK] OpenWebUI deployed."
}

deploy_ollama() {
  echo "==> Deploying Ollama (CPU)..."
  helm upgrade --install ollama oci://registry-1.docker.io/otwld/ollama-helm \
    --namespace ai \
    --values "$HELM_DIR/ollama/values.yaml" \
    --wait \
    --timeout 20m \
    --atomic
  echo "[OK] Ollama deployed."
}

deploy_rag_api() {
  echo "==> Deploying rag-api..."
  helm upgrade --install rag-api "$HELM_DIR/rag-api" \
    --namespace rag \
    --wait \
    --timeout 10m \
    --atomic
  echo "[OK] rag-api deployed."
}

# ── Execute based on argument ─────────────────────────────────────────────────
case "$RELEASE" in
  all)
    deploy_qdrant
    deploy_ollama
    deploy_openwebui
    deploy_rag_api
    ;;
  qdrant)     deploy_qdrant ;;
  openwebui)  deploy_openwebui ;;
  ollama)     deploy_ollama ;;
  rag-api)    deploy_rag_api ;;
  *)
    echo "Unknown release: $RELEASE"
    echo "Usage: $0 [all|qdrant|openwebui|ollama|rag-api]"
    exit 1
    ;;
esac

echo ""
echo "==> All requested releases deployed. Pod status:"
kubectl get pods -n platform
kubectl get pods -n ai
kubectl get pods -n rag
