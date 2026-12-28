#!/usr/bin/env bash
set -u
echo "=== Nodes ==="
kubectl get nodes -o wide
echo
echo "=== KAgent pods ==="
kubectl get pods -n kagent -o wide
echo
echo "=== KAgent deployments ==="
kubectl get deployments -n kagent
echo
echo "=== KAgent secrets (names only) ==="
kubectl get secrets -n kagent
echo
echo "=== PostgreSQL pods ==="
kubectl get pods -n kagent -l app=postgres
echo
echo "=== Recent KAgent events ==="
kubectl get events -n kagent --sort-by=.lastTimestamp | tail -30
echo
echo "=== Controller logs (if available) ==="
kubectl logs deployment/kagent-controller -n kagent --all-containers --tail=100 2>&1 || true
