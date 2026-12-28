# Local AI Agent on GKE — Ollama + Gemma + KAgent

A reproducible development lab for running a local Ollama model in GKE and connecting it to KAgent through an OpenAI-compatible endpoint.

> **Version note:** This repository pins KAgent and its CRDs to `1.1.0` by default because the official 1.1.x Helm installation guide documents the matching database setup SQL and chart flow. You can override `KAGENT_VERSION` after checking the matching release assets. Do not mix CRDs, controller charts, and SQL setup scripts from unrelated releases.

## Architecture

- GKE zonal cluster (or an existing Kubernetes cluster)
- Ollama in the `default` namespace
- Model: `gemma4:e4b` (override with `OLLAMA_MODEL`)
- PostgreSQL in `kagent` namespace for KAgent metadata
- KAgent CRDs and controller/UI via Helm
- `ModelConfig` API: `api.kagent.dev/v1alpha3`
- Ollama exposed internally at `ollama-internal-svc.default.svc.cluster.local:11434`

This is a **development lab**, not a production deployment. The included PostgreSQL manifest uses a PVC and a development password supplied by the installer. Review security, backups, TLS, resource sizing, and network policies before production use.

## Prerequisites

Install and authenticate:

- `gcloud`
- `kubectl`
- Helm 3
- `curl`
- `openssl`

For a fresh GKE cluster, edit `scripts/create-gke-cluster.sh` before running it. The default machine type is `e2-standard-16`; confirm regional quota and cost first.

## Quick start

### 1. Clone and configure

```bash
git clone https://github.com/CloudDevOpsHub/local-ai-agent-k8s-v2.git
cd local-ai-agent-k8s-v2

gcloud auth login
gcloud config set project YOUR_PROJECT_ID
```

Optional environment variables:

```bash
export CLUSTER_NAME="vllm-zonal-cluster"
export ZONE="us-central1-a"
export KAGENT_VERSION="1.1.0"
export OLLAMA_MODEL="gemma4:e4b"
```

### 2. Create or connect to GKE

For a new lab cluster:

```bash
chmod +x scripts/*.sh
./scripts/create-gke-cluster.sh
```

For an existing cluster:

```bash
gcloud container clusters get-credentials YOUR_CLUSTER_NAME --zone YOUR_ZONE
kubectl get nodes
```

### 3. Deploy Ollama

```bash
./scripts/deploy-ollama.sh
```

Wait for the model download to finish:

```bash
kubectl rollout status deployment/ollama-service -n default --timeout=30m
kubectl exec deployment/ollama-service -n default -- ollama list
```

Test the OpenAI-compatible endpoint from inside the cluster:

```bash
kubectl run ollama-curl --rm -i --restart=Never \
  --image=curlimages/curl:8.10.1 -- \
  curl -fsS http://ollama-internal-svc.default.svc.cluster.local:11434/v1/models
```

### 4. Install KAgent with its PostgreSQL prerequisites

```bash
./scripts/install-kagent.sh
```

The script:
1. Creates the `kagent` namespace and installs the KAgent CRDs.
2. Deploys PostgreSQL with a PVC.
3. Downloads the version-matched KAgent database setup SQL.
4. Creates the KAgent owner/read-write roles and connection-string Secrets.
5. Installs/upgrades the KAgent Helm release with those Secret references.
6. Waits for the controller rollout.

The KAgent Helm chart does **not** create PostgreSQL just because `postgresql.enabled=true` is set. The database and its connection Secrets must exist before the controller starts.

### 5. Create the model configuration

```bash
kubectl apply -f manifests/model-config.yml
kubectl get modelconfig -n kagent
```

The `kagent-openai` Secret contains a placeholder key because Ollama's local OpenAI-compatible endpoint does not require a real OpenAI key. This is only suitable for a local lab.

### 6. Open the UI

```bash
kubectl port-forward -n kagent svc/kagent-ui 8080:8080
```

Open <http://localhost:8080>.

## Troubleshooting

### Controller stuck in `ContainerCreating`

```bash
kubectl get pods -n kagent -o wide
kubectl describe pod -n kagent -l app.kubernetes.io/name=kagent
kubectl get events -n kagent --sort-by=.lastTimestamp | tail -30
```

If Events show `FailedMount` for `kagent-postgres-owner` or `kagent-postgres-readwrite`, check:

```bash
kubectl get secrets -n kagent
kubectl get deploy postgres -n kagent
kubectl rollout status deploy/postgres -n kagent
```

The required Secret names and keys are:
- `kagent-postgres-owner` → `ownerConnectionString`
- `kagent-postgres-readwrite` → `readWriteConnectionString`

### UI says it cannot read namespaces, conversations, model configs, MCP servers, or tools

Check the controller first:

```bash
kubectl get pods -n kagent
kubectl rollout status deployment/kagent-controller -n kagent
kubectl logs deployment/kagent-controller -n kagent --all-containers --tail=200
```

Then check database Secrets and PostgreSQL:

```bash
kubectl get secrets -n kagent | grep postgres
kubectl get pods -n kagent | grep postgres
kubectl logs deployment/postgres -n kagent --tail=100
```

### ModelConfig API version error

Check what the installed CRD serves:

```bash
kubectl get crd modelconfigs.api.kagent.dev \
  -o jsonpath='{.spec.group}{"\n"}{range .spec.versions[*]}{.name}{" served="}{.served}{"\n"}{end}'
```

This repo's manifest targets `api.kagent.dev/v1alpha3`. Use the API version actually served by your installed CRD.

### Ollama model endpoint fails

```bash
kubectl get pods -n default -l app=ollama
kubectl logs deployment/ollama-service -n default --tail=100
kubectl exec deployment/ollama-service -n default -- ollama list
```

## Cleanup

This deletes the lab workloads and namespace resources. It does not delete the GKE cluster unless you run the final command.

```bash
kubectl delete -f manifests/ollama-gemma.yml --ignore-not-found
helm uninstall kagent -n kagent || true
helm uninstall kagent-crds -n kagent || true
kubectl delete namespace kagent --wait=false
```

Delete the GKE cluster only when you are sure it is no longer needed:

```bash
gcloud container clusters delete "${CLUSTER_NAME:-vllm-zonal-cluster}" \
  --zone "${ZONE:-us-central1-a}" --quiet
```

## Important scope note: running agents

This repository sets up the Ollama endpoint, KAgent CRDs, controller/UI, database, and ModelConfig. KAgent 1.1.x agent execution also uses Agent Substrate. Follow the matching official 1.1.x installation guide to install and configure Substrate for your Kubernetes environment before expecting agents to execute. Managed GKE clusters need the documented issuer/authentication configuration; do not blindly copy the in-cluster issuer example.

## References

- [KAgent 1.1.x Helm installation](https://www.kagent.dev/docs/kagent/latest/setup/helm/)
- [KAgent model providers](https://www.kagent.dev/docs/kagent/latest/setup/model-providers/about-model-providers/)
- [KAgent Helm reference](https://www.kagent.dev/docs/kagent/latest/reference/helm/)
