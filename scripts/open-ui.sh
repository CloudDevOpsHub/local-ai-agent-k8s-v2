#!/usr/bin/env bash
set -euo pipefail
kubectl port-forward -n kagent svc/kagent-ui 8080:8080
