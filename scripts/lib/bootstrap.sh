#!/usr/bin/env bash
# The only step that uses "kubectl apply": installs Argo CD and one root Application. Every later
# change goes through Git. Used for kind and for EKS, so both get the same platform.
#
#   bootstrap.sh ENV REPO_URL REVISION IMAGE_REGISTRY PROFILE WITH_BACKUP [HELM_PARAMETER=VALUE...]
. "$(dirname "$0")/common.sh"
need kubectl node
env=$1 repo=$2 revision=$3 registry=$4 profile=$5 backup=$6
shift 6

log "bootstrapping Argo CD in context ${KUBE_CONTEXT:-kind-$CLUSTER}"
ensure_ns() { kc create namespace "$1" --dry-run=client -o yaml | kc apply -f - >/dev/null; }

# Random values that must exist before the components that read them. None of them is in Git.
ensure_ns monitoring
if ! kc -n monitoring get secret grafana-admin >/dev/null 2>&1; then
  kc -n monitoring create secret generic grafana-admin --from-literal=username=admin \
    --from-literal=password="$(node -p 'require("crypto").randomBytes(18).toString("base64url")')" >/dev/null
fi
if [ "$env" = local ]; then
  ensure_ns kyverno
  kc -n kyverno create configmap image-signing-key --from-file=publicKey="$STATE/cosign/cosign.pub" --dry-run=client -o yaml | kc apply -f - >/dev/null
  ensure_ns secret-source
  if ! kc -n secret-source get secret sample-api >/dev/null 2>&1; then
    kc -n secret-source create secret generic sample-api --from-literal=revision=r1 \
      --from-literal=api-key="$(node -p 'require("crypto").randomBytes(24).toString("hex")')" >/dev/null
  fi
fi

kubectl kustomize "$ROOT/platform/argo-cd" > "$STATE/argo-cd.yaml"
kc apply --server-side --force-conflicts -f "$STATE/argo-cd.yaml" >/dev/null
kc -n argocd rollout status deployment/argocd-repo-server --timeout=300s
kc -n argocd rollout status statefulset/argocd-application-controller --timeout=300s

{
  cat <<YAML
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: root
  namespace: argocd
  finalizers: [resources-finalizer.argocd.argoproj.io]
spec:
  project: default
  destination: { server: https://kubernetes.default.svc, namespace: argocd }
  source:
    repoURL: $repo
    targetRevision: $revision
    path: platform/apps
    helm:
      valueFiles:
        - values.yaml
        - values-$env.yaml
YAML
  if [ "$profile" = lite ]; then echo "        - values-$env-lite.yaml"; fi
  echo "      parameters:"
  for pair in "repoURL=$repo" "targetRevision=$revision" "env=$env" "imageRegistry=$registry" "$@"; do
    echo "        - { name: \"${pair%%=*}\", value: \"${pair#*=}\" }"
  done
  if [ "$backup" = true ]; then echo '        - { name: apps.velero.enabled, value: "true" }'; fi
  cat <<YAML
  syncPolicy:
    automated: { prune: true, selfHeal: true }
    retry: { limit: -1, refresh: true, backoff: { duration: 15s, factor: 2, maxDuration: 3m } }
YAML
} > "$STATE/root-application.yaml"
kc apply -f "$STATE/root-application.yaml"
