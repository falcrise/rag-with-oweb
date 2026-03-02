# RAG Platform on Azure — Private by Default

A production-grade, **private-by-default** Retrieval-Augmented Generation (RAG) platform
on Azure, built with **Terraform**, **Helm**, and **GitHub Actions**.

## Architecture

```
┌───────────────────────────────────────────────────────────────────────────┐
│  Azure VNet (10.0.0.0/16)                                                 │
│                                                                           │
│  ┌─────────────────────────────────────────────────────────────────────┐  │
│  │ AKS (private cluster, Azure CNI)                                    │  │
│  │                                                                     │  │
│  │  [namespace: platform]    [namespace: ai]      [namespace: rag]    │  │
│  │  qdrant (ClusterIP)       openwebui (ClusterIP) rag-api (ClusterIP) │  │
│  │  port 6333/6334           port 8080             port 8000           │  │
│  │                           ollama (optional, port 11434)            │  │
│  └─────────────────────────────────────────────────────────────────────┘  │
│                                                                           │
│  ┌────────────────┐  ┌─────────────────┐  ┌─────────────────────────┐   │
│  │  ADLS Gen2     │  │   Key Vault      │  │  ACR (Premium)          │   │
│  │  (Private EP)  │  │  (Private EP)    │  │  (Private EP)           │   │
│  └────────────────┘  └─────────────────┘  └─────────────────────────┘   │
└───────────────────────────────────────────────────────────────────────────┘

 Data flow:
   PDF Upload -> ADLS (documents/) -> rag-api ingest -> embed -> Qdrant
   User Query -> OpenWebUI -> rag-api query -> Qdrant (retrieve) + Ollama (generate)

 Laptop GPU (Option B):
   Laptop (Ollama/vLLM) --VPN (Tailscale/WireGuard)--> AKS ExternalName Service
```

## Repository Layout

```
.
├── .github/workflows/
│   ├── terraform-plan.yml       # PR: fmt + validate + plan
│   ├── terraform-apply.yml      # push/main: apply
│   ├── terraform-destroy.yml    # manual: destroy with confirmation
│   └── helm-deploy.yml          # manual/auto: Helm installs
├── infra/terraform/
│   ├── main.tf                  # Module orchestration
│   ├── versions.tf              # Provider version pins
│   ├── variables.tf             # All inputs
│   ├── outputs.tf               # Key resource identifiers
│   ├── providers.tf             # azurerm + helm + kubernetes
│   ├── backend.tf               # Remote state (Azure Blob)
│   ├── environments/
│   │   └── dev.tfvars           # Dev overrides
│   └── modules/
│       ├── networking/          # VNet, subnets, NSGs, private DNS
│       ├── aks/                 # Private AKS + workload pool
│       ├── acr/                 # ACR Premium + private link
│       ├── storage/             # ADLS Gen2 + private endpoints
│       ├── keyvault/            # Key Vault + private endpoint
│       └── monitoring/          # Log Analytics
├── k8s/helm/
│   ├── qdrant/values.yaml       # Vector DB (namespace: platform)
│   ├── openwebui/
│   │   ├── values.yaml          # Chat UI (namespace: ai)
│   │   └── laptop-llm-service.yaml  # ExternalName -> laptop GPU
│   ├── ollama/values.yaml       # CPU Ollama (namespace: ai)
│   └── rag-api/                 # FastAPI RAG service (namespace: rag)
│       ├── Chart.yaml
│       ├── values.yaml
│       └── templates/
├── rag-api/                     # FastAPI application source
│   ├── Dockerfile
│   ├── requirements.txt
│   └── app/main.py
└── scripts/
    ├── bootstrap_state.sh       # Idempotent TF state bootstrap
    ├── aks_get_credentials.sh   # Get kubeconfig (run from inside VNet)
    ├── helm_deploy.sh           # Helm install/upgrade all releases
    └── deploy_all.sh            # End-to-end deploy script
```

## Prerequisites

| Tool | Version | Notes |
|------|---------|-------|
| Terraform | >= 1.7 | |
| Azure CLI (`az`) | >= 2.60 | |
| Helm | >= 3.14 | |
| kubectl | >= 1.29 | |
| Docker | any | For building `rag-api` image |
| Ollama | any | Laptop only (optional) |

**Azure permissions required:**
- Contributor on the target subscription
- User Access Administrator (for RBAC assignments) or Owner

---

## 1. Azure OIDC Setup for GitHub Actions

GitHub Actions authenticates to Azure using **federated credentials** — no long-lived secrets.

### 1.1 Create an Entra App Registration

```bash
APP_ID=$(az ad app create --display-name "github-rag-platform" --query appId -o tsv)
SP_OBJ_ID=$(az ad sp create --id "$APP_ID" --query id -o tsv)
echo "App ID: $APP_ID  |  SP Object ID: $SP_OBJ_ID"
```

### 1.2 Add Federated Credentials

```bash
GITHUB_ORG="YOUR_GITHUB_ORG"
GITHUB_REPO="YOUR_GITHUB_REPO"

# Push to main
az ad app federated-credential create --id "$APP_ID" --parameters \
  '{"name":"github-main","issuer":"https://token.actions.githubusercontent.com",
    "subject":"repo:'"$GITHUB_ORG/$GITHUB_REPO"':ref:refs/heads/main",
    "audiences":["api://AzureADTokenExchange"]}'

# Pull requests
az ad app federated-credential create --id "$APP_ID" --parameters \
  '{"name":"github-pr","issuer":"https://token.actions.githubusercontent.com",
    "subject":"repo:'"$GITHUB_ORG/$GITHUB_REPO"':pull_request",
    "audiences":["api://AzureADTokenExchange"]}'

# Production environment (apply/destroy)
az ad app federated-credential create --id "$APP_ID" --parameters \
  '{"name":"github-env-production","issuer":"https://token.actions.githubusercontent.com",
    "subject":"repo:'"$GITHUB_ORG/$GITHUB_REPO"':environment:production",
    "audiences":["api://AzureADTokenExchange"]}'
```

### 1.3 Assign RBAC

```bash
SUBSCRIPTION_ID=$(az account show --query id -o tsv)

az role assignment create --assignee "$APP_ID" \
  --role "Contributor" --scope "/subscriptions/$SUBSCRIPTION_ID"

az role assignment create --assignee "$APP_ID" \
  --role "User Access Administrator" --scope "/subscriptions/$SUBSCRIPTION_ID"
```

---

## 2. Required GitHub Variables and Secrets

Configure in **Settings → Secrets and variables → Actions**:

### Variables (`vars.*`)

| Variable | Description | Example |
|----------|-------------|---------|
| `AZURE_CLIENT_ID` | App Registration Client ID | `xxxxxxxx-...` |
| `AZURE_TENANT_ID` | Azure Tenant ID | `xxxxxxxx-...` |
| `AZURE_SUBSCRIPTION_ID` | Subscription ID | `xxxxxxxx-...` |
| `ENVIRONMENT` | Terraform environment | `dev` |
| `TF_BACKEND_RG` | TF state resource group | `rg-tfstate` |
| `TF_BACKEND_STORAGE_ACCOUNT` | TF state storage account | `stgtfstate1a2b3c` |
| `AZURE_RESOURCE_GROUP` | Main RG (set after first apply) | `rg-ragplatform-dev` |
| `AKS_CLUSTER_NAME` | AKS cluster name (set after first apply) | `aks-ragplatform-dev-abc123` |

### Secrets

None required — full OIDC + Workload Identity design.

---

## 3. Bootstrap Steps (First-Time)

### 3.1 Bootstrap Terraform State

```bash
export AZURE_SUBSCRIPTION_ID="<your-sub-id>"
export TF_BACKEND_RG="rg-tfstate"
export TF_BACKEND_LOCATION="eastus"
export TF_BACKEND_STORAGE_ACCOUNT="stgtfstate$(openssl rand -hex 3)"

./scripts/bootstrap_state.sh
# Save TF_BACKEND_STORAGE_ACCOUNT -> set as GitHub Variable
```

### 3.2 Initialize and Apply Terraform

```bash
cd infra/terraform

terraform init \
  -backend-config="resource_group_name=$TF_BACKEND_RG" \
  -backend-config="storage_account_name=$TF_BACKEND_STORAGE_ACCOUNT"

terraform plan  -var-file="environments/dev.tfvars"
terraform apply -var-file="environments/dev.tfvars"

# After apply — set these as GitHub Variables:
terraform output -raw resource_group_name   # -> AZURE_RESOURCE_GROUP
terraform output -raw aks_cluster_name      # -> AKS_CLUSTER_NAME
```

### 3.3 One-shot local deploy (alternative)

```bash
export TF_BACKEND_RG="rg-tfstate"
export TF_BACKEND_STORAGE_ACCOUNT="stgtfstate1a2b3c"
export AZURE_SUBSCRIPTION_ID="<sub>"
export ENVIRONMENT="dev"

./scripts/deploy_all.sh
```

---

## 4. Running Workflows

### `terraform-plan.yml` — triggered on PR
Runs `fmt`, `validate`, `plan`; posts plan as PR comment.

### `terraform-apply.yml` — triggered on push to `main`
Requires **GitHub Environment `production`** approval gate.

### `terraform-destroy.yml` — manual

```
Actions → Terraform Destroy → Run workflow
  confirm_environment: dev      <- must match ENVIRONMENT variable exactly
  dry_run: false                <- true = plan-only, false = execute
```

### `helm-deploy.yml` — manual or post-apply

```
Actions → Helm Deploy → Run workflow
  release: all    <- or: qdrant | openwebui | ollama | rag-api
```

---

## 5. Accessing Private AKS

AKS has no public API endpoint. Two approaches:

### Option A: Self-Hosted Runner inside the VNet (Recommended)

1. Deploy a VM in `jumpbox-subnet` (e.g. `Standard_B2s`).
2. Install the GitHub Actions runner:
   ```bash
   mkdir actions-runner && cd actions-runner
   # Download from https://github.com/actions/runner/releases
   curl -o runner.tar.gz -L "<runner-download-url>"
   tar xzf runner.tar.gz
   ./config.sh \
     --url "https://github.com/$GITHUB_ORG/$GITHUB_REPO" \
     --token "$RUNNER_TOKEN" \
     --labels "azure-vnet,self-hosted"
   sudo ./svc.sh install && sudo ./svc.sh start
   ```
3. The `helm-deploy.yml` workflow targets `[self-hosted, azure-vnet]` runners automatically.

### Option B: Manual via Jumpbox SSH

```bash
ssh azureuser@<jumpbox-ip>
./scripts/aks_get_credentials.sh
./scripts/helm_deploy.sh all
```

---

## 6. Laptop GPU Integration

### 6.1 Install Tailscale on Laptop and Jumpbox

```bash
# Laptop
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
LAPTOP_VPN_IP=$(tailscale ip -4)
echo "Laptop Tailscale IP: $LAPTOP_VPN_IP"

# Jumpbox / self-hosted runner
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up --authkey=tskey-auth-XXXXXXXX
```

### 6.2 Run Ollama on Laptop (GPU-accelerated)

```bash
curl -fsSL https://ollama.com/install.sh | sh
ollama pull mistral:7b-q4_0   # or phi3:mini, llama3:8b, etc.
OLLAMA_HOST=0.0.0.0 ollama serve
```

**vLLM alternative:**
```bash
pip install vllm
python -m vllm.entrypoints.openai.api_server \
  --model mistralai/Mistral-7B-Instruct-v0.2 \
  --host 0.0.0.0 --port 8000
```

### 6.3 Verify from AKS

```bash
kubectl run vpntest --rm -it --image=curlimages/curl --restart=Never -- \
  curl http://${LAPTOP_VPN_IP}:11434/api/version
```

### 6.4 Create ExternalName Service in AKS

```bash
sed "s/REPLACE_WITH_LAPTOP_VPN_IP/$LAPTOP_VPN_IP/" \
  k8s/helm/openwebui/laptop-llm-service.yaml \
  | kubectl apply -f -
```

### 6.5 Switch OpenWebUI to Laptop

Edit `k8s/helm/openwebui/values.yaml`:
```yaml
extraEnvVars:
  - name: OLLAMA_BASE_URL
    value: "http://laptop-llm.ai.svc.cluster.local:11434"
```
Then: `./scripts/helm_deploy.sh openwebui`

---

## 7. RAG API — PDF Ingestion

### Build and Push

```bash
ACR=$(cd infra/terraform && terraform output -raw acr_login_server)
az acr login --name "${ACR%%.*}"
docker build -t "$ACR/rag-api:latest" ./rag-api
docker push "$ACR/rag-api:latest"
sed -i "s|REPLACE_WITH_ACR_LOGIN_SERVER|$ACR|" k8s/helm/rag-api/values.yaml
```

### Ingest a PDF

```bash
kubectl port-forward svc/rag-api 8000:8000 -n rag &
curl -X POST http://localhost:8000/ingest -F "file=@/path/to/doc.pdf"
```

### Query

```bash
curl -X POST http://localhost:8000/query \
  -H "Content-Type: application/json" \
  -d '{"question": "Summarize the main findings."}'
```

Re-indexing: upload new PDFs and call `/ingest` again — fully idempotent (upserts in Qdrant).

---

## 8. Validation Checklist

- [ ] `terraform apply` exits 0
- [ ] `kubectl get nodes` → all `Ready`
- [ ] `kubectl get pods -n platform` → qdrant Running
- [ ] `kubectl get pods -n ai` → openwebui (+ ollama) Running
- [ ] `kubectl get pods -n rag` → rag-api Running
- [ ] Qdrant: `kubectl exec -n platform deploy/qdrant -- curl -s localhost:6333/healthz`
- [ ] Ollama version: `kubectl exec -n ai deploy/ollama -- curl -s localhost:11434/api/version`
- [ ] OpenWebUI: `kubectl port-forward svc/openwebui 8080:8080 -n ai` → http://localhost:8080
- [ ] rag-api health: curl http://localhost:8000/healthz (after port-forward)
- [ ] PDF ingest + query roundtrip
- [ ] (Option B) Laptop Ollama reachable from AKS pod

---

## 9. Cost Estimate (dev, eastus)

| Resource | Approx/Month |
|----------|-------------|
| AKS system pool (2x Standard_D4s_v3) | ~$280 |
| AKS workload pool (2x Standard_D4s_v3) | ~$280 |
| ACR Premium | ~$50 |
| Storage + Key Vault | ~$10 |
| Log Analytics | ~$5–20 |
| **Total** | **~$625–640** |

Scale workload pool to 0 when idle to cut costs ~50%:
```bash
az aks nodepool scale -g <RG> -n <CLUSTER> --nodepool-name workload --node-count 0
```

---

## 10. Security Notes

- No public AKS endpoint, ACR, Storage, or Key Vault
- OIDC in all workflows — zero stored Azure credentials
- Workload Identity for pod-to-Azure auth (no key files)
- Key Vault RBAC (not legacy access policies)
- TLS 1.2+ and blob soft-delete enforced
- NSG denies all inbound on AKS subnet by default

---

## References

```
# Private AKS:        https://learn.microsoft.com/azure/aks/private-cluster
# Workload Identity:  https://learn.microsoft.com/azure/aks/workload-identity-overview
# GitHub OIDC Azure:  https://docs.github.com/actions/deployment/security-hardening-your-deployments/configuring-openid-connect-in-azure
# Qdrant Helm:        https://github.com/qdrant/qdrant-helm
# OpenWebUI Helm:     https://helm.openwebui.com
# Tailscale:          https://tailscale.com/kb/1137/cli/
# azurerm provider:   https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs
# Ollama:             https://ollama.com/
# vLLM:               https://docs.vllm.ai/
```
