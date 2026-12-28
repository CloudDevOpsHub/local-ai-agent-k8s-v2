#!/usr/bin/env bash
set -euo pipefail
kubectl apply -f manifests/ollama-gemma.yml
kubectl rollout status deployment/ollama-service -n default --timeout=30m
kubectl exec deployment/ollama-service -n default -- ollama list
