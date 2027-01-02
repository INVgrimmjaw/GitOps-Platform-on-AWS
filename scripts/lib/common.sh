# shellcheck shell=bash disable=SC2034
# Shared by all scripts. Source it, do not run it.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
STATE="${STATE:-$ROOT/.local}"
CLUSTER=gitops-platform
REGISTRY_CONTAINER=gitops-platform-registry
GIT_CONTAINER=gitops-platform-git
OBJECTS_CONTAINER=gitops-platform-objects
REGISTRY_PORT=5011  # on this computer, for docker push
GATEWAY_PORT=8088   # on this computer, for the browser
# Names inside the cluster network. The registry speaks plain HTTP: each client is told so (containerd
# in local-up.sh, cosign in local-release.sh, Kyverno in policies/overlays/local). Its name must end in
# .localhost: Kyverno 1.20 forgets that setting when it reads signatures in cosign 3's format, and then
# only such names are still read over HTTP. With any other name it reports "no signatures found".
REGISTRY=registry.localhost:5000
LOCAL_REPO_URL=http://git.local:8080/git/platform.git

# shellcheck source=versions.sh
. "$ROOT/scripts/lib/versions.sh"
mkdir -p "$STATE"

log() { printf '\033[1m==> %s\033[0m\n' "$*" >&2; }
die() { printf '\033[31merror:\033[0m %s\n' "$*" >&2; exit 1; }
need() { for tool in "$@"; do command -v "$tool" >/dev/null || die "$tool is not installed"; done; }

# docker without the path rewriting of Git Bash on Windows.
dk() { MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' docker "$@"; }

# Every cluster command names its kubeconfig file and context. Your own kubeconfig and its current
# context are never read or changed, so these scripts cannot reach another cluster by accident.
kc() { kubectl --kubeconfig "$STATE/kubeconfig" --context "${KUBE_CONTEXT:-kind-$CLUSTER}" "$@"; }

running() { [ "$(dk inspect -f '{{.State.Running}}' "$1" 2>/dev/null)" = true ]; }

require_cluster() {
  [ -f "$STATE/kubeconfig" ] || die "no cluster yet: run scripts/local-up.sh first"
  kc get --raw /readyz >/dev/null || die "the cluster does not answer"
}

# wait_for SECONDS DESCRIPTION COMMAND...
wait_for() {
  local limit=$1 what=$2 start=$SECONDS
  shift 2
  until "$@" >/dev/null 2>&1; do
    [ $((SECONDS - start)) -lt "$limit" ] || die "gave up after ${limit}s waiting for: $what"
    sleep 3
  done
  log "$what (after $((SECONDS - start))s)"
}

prom_query() { # instant query, prints the JSON answer
  kc get --raw "/api/v1/namespaces/monitoring/services/monitoring-prometheus:9090/proxy/api/v1/query?query=$(node -p 'encodeURIComponent(process.argv[1])' "$1")"
}
