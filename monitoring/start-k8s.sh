#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Use only your local demo cluster. Monitoring is separate from Argo CD's k8s/ app.
kubectl get nodes
kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -
kubectl -n monitoring create configmap prometheus-config \
  --from-file=prometheus.yml=monitoring/cluster/prometheus.yml \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl -n monitoring create configmap grafana-datasources \
  --from-file=monitoring/grafana/provisioning/datasources/datasources.yml \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl -n monitoring create configmap grafana-providers \
  --from-file=monitoring/grafana/provisioning/dashboards/dashboards.yml \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl -n monitoring create configmap grafana-dashboards \
  --from-file=dashboards/deployment-tracker.json \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f monitoring/cluster/stack.yaml
kubectl -n monitoring rollout status deployment/prometheus --timeout=300s
kubectl -n monitoring rollout status deployment/grafana --timeout=300s
echo "Open separate terminals for these local-only port forwards:"
echo "kubectl -n monitoring port-forward svc/prometheus 9090:9090"
echo "kubectl -n monitoring port-forward svc/grafana 3000:3000"
