# vllm-aks-terraform

Self-host an OpenAI-compatible LLM endpoint on AKS, on a single cheap GPU that
**scales to zero when idle**. Serves [Qwen2.5-7B-Instruct (AWQ)](https://huggingface.co/Qwen/Qwen2.5-7B-Instruct-AWQ)
with [vLLM](https://docs.vllm.ai/), provisioned with Terraform.

> ⚠️ This spins up a **GPU VM in Azure (real money)**. Don't leave it running.
> See [Cost & teardown](#cost--teardown).

## What you get

- An OpenAI-compatible `/v1/chat/completions` API you can point any OpenAI client at.
- Qwen2.5-7B-Instruct (AWQ 4-bit) served by vLLM on a single NVIDIA T4.
- The whole thing built — and destroyed — from Terraform.
- Optional request-driven **scale-to-zero** so the GPU costs nothing while idle.

## Layout

```
terraform/
  01-cluster/    # RG, Log Analytics, AKS + system pool, GPU node pool
  02-platform/   # ingress-nginx, KEDA (+ HTTP add-on), the vLLM workload
charts/vllm/     # local Helm chart for the vLLM deployment
k8s/
  httpscaledobject.yaml   # Phase 2: request-driven scale-to-zero
```

Deployment is **two Terraform stages on purpose**: the in-cluster providers
(Helm/Kubernetes) can't configure a cluster that doesn't exist yet, so cluster
creation and platform install are separate `apply`s. State is **local** by
default — switch to a remote `azurerm` backend by adding a `backend "azurerm"`
block to each stage's `versions.tf`.

---

## Prerequisites

- `terraform` ≥ 1.6, `az` CLI (run `az login` first), `kubectl`, and `openssl`
  (for generating the API key).
- **GPU quota — the day-one blocker.** New subscriptions have **0** vCPU quota for
  the NC T4 family. Request it *before* applying:
  ```bash
  az vm list-usage --location uksouth \
    --query "[?contains(localName,'NCAS')].{Family:localName, Used:currentValue, Limit:limit}" -o table
  ```
  If `Limit` is 0, request an increase: portal → **Quotas → Compute** → region
  UK South → search `NCASv3_T4` → request ≥ 4 vCPUs. Fallback SKU if T4 is refused:
  `Standard_NV6ads_A10_v5` (set `gpu_vm_size`).

---

## Setup guide

### Step 1 — Build the cluster (stage 01)

```bash
cd terraform/01-cluster
cp terraform.tfvars.example terraform.tfvars   # edit if you want a different region/SKU
terraform init
terraform apply                                 # ~10 min
```

### Step 2 — Point kubectl at the new cluster

The exact command is also printed as the `get_credentials_command` output:

```bash
az aks get-credentials --resource-group rg-vllm-poc-uksouth --name aks-vllm-poc
kubectl get nodes        # you should see system nodes + one gpu node, all Ready
```

### Step 3 — Generate your API key

The endpoint is protected by a bearer token. Generate a strong one and keep it
handy — you'll paste it into the stage-02 vars next:

```bash
openssl rand -hex 32
```

> Treat this like a password. `terraform.tfvars` is gitignored so you won't
> commit it by accident.

### Step 4 — Install the platform + vLLM (stage 02)

```bash
cd ../02-platform
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars`:
- `resource_group_name` / `cluster_name` — copy from the stage-01 outputs
  (`terraform output` in `01-cluster`).
- `vllm_api_key` — paste the token from Step 3.

Then:

```bash
terraform init
terraform apply        # pulls a ~9 GB image + downloads the model — give it a few min
```

### Step 5 — Talk to the model

The first call is slow (the model loads into VRAM); after that it's quick.

**Option A — port-forward (always works).** This is the most reliable way to
reach it from your machine, and it avoids any public-IP / firewall surprises:

```bash
# Terminal 1 — leave running:
kubectl port-forward -n vllm svc/vllm 8000:80

# Terminal 2:
KEY=$(kubectl get secret -n vllm vllm-api-key -o jsonpath='{.data.api-key}' | base64 -d)
curl -s http://localhost:8000/v1/chat/completions \
  -H "Authorization: Bearer $KEY" -H "Content-Type: application/json" \
  -d '{"model":"Qwen/Qwen2.5-7B-Instruct-AWQ","messages":[{"role":"user","content":"hello"}]}'
```

**Option B — public ingress IP.** Once ingress-nginx has an external IP:

```bash
INGRESS_IP=$(kubectl get ingress -n vllm vllm -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
KEY=$(kubectl get secret -n vllm vllm-api-key -o jsonpath='{.data.api-key}' | base64 -d)
curl http://$INGRESS_IP/v1/chat/completions \
  -H "Authorization: Bearer $KEY" -H "Content-Type: application/json" \
  -d '{"model":"Qwen/Qwen2.5-7B-Instruct-AWQ","messages":[{"role":"user","content":"hello"}]}'
```

> If Option B times out, it's almost always the network *to* the public IP (a
> corporate VPN, Tailscale capturing the route, or a restrictive NSG) — not the
> cluster. Use Option A to confirm the model is healthy, then sort the network path.

Because the endpoint is OpenAI-compatible, you can also point any OpenAI SDK at
`http://localhost:8000/v1` (or the ingress IP) using that key as the API key.

### Lost your API key?

It's stored in the cluster — read it back any time:

```bash
kubectl get secret -n vllm vllm-api-key -o jsonpath='{.data.api-key}' | base64 -d; echo
```

---

## Phase 2 — Scale to zero

Let the GPU pool drop to zero nodes when idle so it costs nothing between sessions:

```bash
# Allow the GPU node pool to scale down to zero
cd terraform/01-cluster
terraform apply -var gpu_min_count=0

# Wire request-driven wake-up (see comments in the file for ingress routing)
kubectl apply -f k8s/httpscaledobject.yaml
```

The first request after an idle period is slow (a GPU node has to be
provisioned and the model reloaded), then fast again.

---

## Cost & teardown

- T4 (`Standard_NC4as_T4_v3`) ≈ £0.40/hr. The system pool is a few £/month.
- **Hard rule: never leave the GPU node up overnight.** Either run Phase 2
  (scale-to-zero) or drop the GPU pool to zero between sessions:
  ```bash
  cd terraform/01-cluster && terraform apply -var gpu_min_count=0 -var gpu_max_count=0
  ```
- Full teardown (reverse order of creation):
  ```bash
  cd terraform/02-platform && terraform destroy
  cd ../01-cluster && terraform destroy
  ```

---

## Known simplifications (PoC)

- **AKS-managed GPU driver**, not the NVIDIA GPU Operator. Reliable path to a serving
  GPU; vLLM exposes its own Prometheus metrics at `/metrics`. GPU Operator (DCGM
  hardware metrics) is an optional upgrade.
- **HTTP + API key** at the ingress; TLS (cert-manager) is a follow-up.
- Chart versions and the `vllm/vllm-openai` image tag should be pinned/verified
  before a production-ish apply.

## Troubleshooting notes (T4 / Turing)

The T4 is an older `sm_75` GPU, so a few modern vLLM defaults have to be overridden
(all already set in `charts/vllm/values.yaml`):

- `--attention-backend TRITON_ATTN` — the default FlashInfer backend CUDA-faults below `sm_80`.
- `--dtype half` — the T4 has no bfloat16.
- `--quantization awq` — the faster `awq_marlin` kernel needs newer hardware.
- `enableServiceLinks: false` on the pod — avoids a `VLLM_PORT` env-var collision
  (the Service is named `vllm`, so Kubernetes injects `VLLM_PORT` as a URI, which
  crashes the engine).
