#!/usr/bin/env bash
# Removes everything that local-up.sh created, and nothing else: each object is named explicitly.
#
#   scripts/local-down.sh [--keep-images]   keep the local registry, so the next start is faster
. "$(dirname "$0")/lib/common.sh"
need docker kind

kind delete cluster --name "$CLUSTER" --kubeconfig "$STATE/kubeconfig"
dk rm -f "$GIT_CONTAINER" "$OBJECTS_CONTAINER" >/dev/null 2>&1 || true
dk volume rm gitops-platform-objects >/dev/null 2>&1 || true
rm -rf "$STATE/gitops" "$STATE/kubeconfig" "$STATE/objects-secret" "$STATE/credentials-velero"
if [ "${1:-}" != --keep-images ]; then
  dk rm -f "$REGISTRY_CONTAINER" >/dev/null 2>&1 || true
  dk volume rm gitops-platform-registry >/dev/null 2>&1 || true
  rm -rf "$STATE/digests.env" "$STATE/cosign"
fi
log "the local platform is gone"
