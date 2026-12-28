#!/usr/bin/env bash
set -euo pipefail

KAGENT_VERSION="${KAGENT_VERSION:-1.1.0}"
KAGENT_OWNER_PASSWORD="${KAGENT_OWNER_PASSWORD:-$(openssl rand -hex 24)}"
KAGENT_READWRITE_PASSWORD="${KAGENT_READWRITE_PASSWORD:-$(openssl rand -hex 24)}"
POSTGRES_ADMIN_PASSWORD="${POSTGRES_ADMIN_PASSWORD:-$(openssl rand -hex 24)}"

command -v helm >/dev/null
command -v kubectl >/dev/null
command -v curl >/dev/null
command -v openssl >/dev/null

kubectl create namespace kagent --dry-run=client -o yaml | kubectl apply -f -

kubectl create secret generic postgres-admin -n kagent \
  --from-literal=password="${POSTGRES_ADMIN_PASSWORD}" \
  --dry-run=client -o yaml | kubectl apply -f -

helm upgrade --install kagent-crds \
  oci://ghcr.io/kagent-dev/kagent/helm/kagent-crds \
  --version "${KAGENT_VERSION}" \
  --namespace kagent --create-namespace --wait

kubectl apply -f manifests/postgres.yml
kubectl rollout status deployment/postgres -n kagent --timeout=180s

tmpdir="$(mktemp -d)"
trap 'rm -rf "${tmpdir}"' EXIT
curl -fsSLo "${tmpdir}/kagent-setup.sql" \
  "https://raw.githubusercontent.com/kagent-dev/kagent/refs/tags/v${KAGENT_VERSION}/go/core/pkg/postgressetup/setup.sql"

kubectl exec -i -n kagent deploy/postgres -- \
  env KAGENT_OWNER_PASSWORD="${KAGENT_OWNER_PASSWORD}" \
      KAGENT_READWRITE_PASSWORD="${KAGENT_READWRITE_PASSWORD}" \
  psql -U postgres -d kagent --no-psqlrc --set=ON_ERROR_STOP=1 --single-transaction \
    --set=kagent_schema=kagent \
    --set=kagent_owner_role=kagent_owner \
    --set=kagent_owner_user=kagent_owner_user \
    --set=kagent_readwrite_role=kagent_readwrite \
    --set=kagent_readwrite_user=kagent_readwrite_user \
    --command='\\getenv kagent_owner_password KAGENT_OWNER_PASSWORD' \
    --command='\\getenv kagent_readwrite_password KAGENT_READWRITE_PASSWORD' \
    --file=/dev/stdin < "${tmpdir}/kagent-setup.sql"

DB="postgres.kagent.svc:5432/kagent?sslmode=disable"
kubectl create secret generic kagent-postgres-owner -n kagent \
  --from-literal=ownerConnectionString="postgresql://kagent_owner_user:${KAGENT_OWNER_PASSWORD}@${DB}" \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl create secret generic kagent-postgres-readwrite -n kagent \
  --from-literal=readWriteConnectionString="postgresql://kagent_readwrite_user:${KAGENT_READWRITE_PASSWORD}@${DB}" \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl create secret generic kagent-openai -n kagent \
  --from-literal=OPENAI_API_KEY=dummy-key \
  --dry-run=client -o yaml | kubectl apply -f -

cat > "${tmpdir}/kagent-values.yaml" <<'EOF'
database:
  postgres:
    ownerConnectionStringSecretRef:
      name: kagent-postgres-owner
      key: ownerConnectionString
    readWriteConnectionStringSecretRef:
      name: kagent-postgres-readwrite
      key: readWriteConnectionString
    clientCertificate:
      enabled: false
EOF

helm upgrade --install kagent \
  oci://ghcr.io/kagent-dev/kagent/helm/kagent \
  --version "${KAGENT_VERSION}" \
  --namespace kagent \
  --timeout 12m \
  -f "${tmpdir}/kagent-values.yaml"

kubectl rollout status deployment/kagent-controller -n kagent --timeout=300s

echo
echo "KAgent controller is ready."
echo "Database secrets:"
kubectl get secret kagent-postgres-owner kagent-postgres-readwrite -n kagent
echo
echo "Apply the Ollama ModelConfig with:"
echo "  kubectl apply -f manifests/model-config.yml"
echo
echo "Generated database passwords are not printed. Keep the Kubernetes Secrets safe."
