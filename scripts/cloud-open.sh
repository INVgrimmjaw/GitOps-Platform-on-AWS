#!/usr/bin/env bash
# Opens the dev environment on this computer through the Kubernetes API. Nothing is published.
#
#   scripts/cloud-open.sh app|argocd|grafana|prometheus
. "$(dirname "$0")/lib/common.sh"
need kubectl
export STATE="$ROOT/.local/dev" KUBE_CONTEXT="${KUBE_CONTEXT:-gitops-platform-dev}"
case "${1:-app}" in
  app) log "http://sample-dev.localhost:8090 and http://sample-prod.localhost:8090"; kc -n traefik port-forward svc/traefik 8090:80 ;;
  argocd) log "https://localhost:8443"; kc -n argocd port-forward svc/argocd-server 8443:443 ;;
  grafana) log "http://localhost:3001"; kc -n monitoring port-forward svc/kube-prometheus-stack-grafana 3001:80 ;;
  prometheus) log "http://localhost:9090"; kc -n monitoring port-forward svc/monitoring-prometheus 9090:9090 ;;
  *) die "unknown target: $1" ;;
esac
