#!/usr/bin/env bash
set -euo pipefail

PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null)}"
CLUSTER_NAME="${CLUSTER_NAME:-vllm-zonal-cluster}"
ZONE="${ZONE:-us-central1-a}"
MACHINE_TYPE="${MACHINE_TYPE:-e2-standard-16}"
NUM_NODES="${NUM_NODES:-1}"

if [[ -z "${PROJECT_ID}" || "${PROJECT_ID}" == "(unset)" ]]; then
  echo "Set PROJECT_ID or run: gcloud config set project YOUR_PROJECT_ID" >&2
  exit 1
fi

echo "Creating GKE cluster ${CLUSTER_NAME} in ${ZONE} (project ${PROJECT_ID})"
echo "Review machine type, quota, and estimated cost before continuing."
read -r -p "Continue? [y/N] " answer
[[ "${answer}" =~ ^[Yy]$ ]] || exit 1

gcloud container clusters create "${CLUSTER_NAME}" \
  --project="${PROJECT_ID}" \
  --zone="${ZONE}" \
  --num-nodes="${NUM_NODES}" \
  --machine-type="${MACHINE_TYPE}" \
  --release-channel=stable

gcloud container clusters get-credentials "${CLUSTER_NAME}" \
  --project="${PROJECT_ID}" --zone="${ZONE}"

kubectl get nodes
