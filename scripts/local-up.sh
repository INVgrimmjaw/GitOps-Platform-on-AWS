#!/usr/bin/env bash
# Creates the whole local platform: kind cluster, registry, Git server, Argo CD and everything that
# Argo CD then deploys. Safe to run again.
#
#   scripts/local-up.sh [--profile full|lite] [--with-backup]
. "$(dirname "$0")/lib/common.sh"
need docker kind kubectl git node

profile="" backup=false
while [ $# -gt 0 ]; do
  case "$1" in
    --profile) profile=${2:?full or lite}; shift 2 ;;
    --with-backup) backup=true; shift ;;
    *) die "unknown option: $1" ;;
  esac
done

memory_mib=$(($(dk info --format '{{.MemTotal}}') / 1048576))
if [ -z "$profile" ]; then
  if [ "$memory_mib" -ge 6000 ]; then profile=full; else profile=lite; fi
fi
case "$profile" in full | lite) ;; *) die "profile must be full or lite" ;; esac
log "Docker has ${memory_mib} MiB of memory: using the $profile profile"
[ "$memory_mib" -ge 3500 ] || log "WARNING: less than 3500 MiB. Stop other containers first, or give Docker more memory."

started=$SECONDS

# --- cluster ------------------------------------------------------------------------------------
if ! kind get clusters 2>/dev/null | grep -x "$CLUSTER" >/dev/null; then
  log "creating the kind cluster"
  kind create cluster --name "$CLUSTER" --image "$KIND_NODE_IMAGE" --kubeconfig "$STATE/kubeconfig" --config - <<YAML
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
  - role: control-plane
    extraPortMappings:
      - { containerPort: 30080, hostPort: $GATEWAY_PORT, listenAddress: 127.0.0.1 }
YAML
fi
kind export kubeconfig --name "$CLUSTER" --kubeconfig "$STATE/kubeconfig" 2>/dev/null
log "cluster context: kind-$CLUSTER (in .local/kubeconfig)"

# --- registry and Git server, on the network of the cluster --------------------------------------
if ! running "$REGISTRY_CONTAINER"; then
  dk rm -f "$REGISTRY_CONTAINER" >/dev/null 2>&1 || true
  dk run -d --name "$REGISTRY_CONTAINER" --restart unless-stopped --network kind --network-alias registry.localhost \
    -p "127.0.0.1:$REGISTRY_PORT:5000" -v gitops-platform-registry:/var/lib/registry --memory 128m "$REGISTRY_IMAGE" >/dev/null
fi
if ! running "$GIT_CONTAINER"; then
  dk rm -f "$GIT_CONTAINER" >/dev/null 2>&1 || true
  (cd "$ROOT/scripts/local/git-server" && dk build -q -t gitops-platform/git-server .) >/dev/null
  dk run -d --name "$GIT_CONTAINER" --restart unless-stopped --network kind --network-alias git.local \
    --memory 64m gitops-platform/git-server >/dev/null
  rm -rf "$STATE/gitops" # the new server is empty, so the local history starts again as well
fi
if $backup && ! running "$OBJECTS_CONTAINER"; then
  dk rm -f "$OBJECTS_CONTAINER" >/dev/null 2>&1 || true
  [ -f "$STATE/objects-secret" ] || node -p 'require("crypto").randomBytes(24).toString("hex")' > "$STATE/objects-secret"
  dk run -d --name "$OBJECTS_CONTAINER" --restart unless-stopped --network kind --network-alias objects.local \
    --memory 128m -v gitops-platform-objects:/data -e ROOT_ACCESS_KEY=velero -e ROOT_SECRET_KEY="$(cat "$STATE/objects-secret")" \
    --entrypoint sh "$OBJECTS_IMAGE" -c 'mkdir -p /data/velero && exec versitygw posix /data' >/dev/null
fi
for node in $(kind get nodes --name "$CLUSTER"); do
  printf '[host."http://%s"]\n' "$REGISTRY" |
    dk exec -i "$node" sh -c "mkdir -p /etc/containerd/certs.d/$REGISTRY && cat > /etc/containerd/certs.d/$REGISTRY/hosts.toml"
done

# --- images and configuration --------------------------------------------------------------------
[ -f "$STATE/digests.env" ] || bash "$ROOT/scripts/local-release.sh" --no-sync 1.0.0
bash "$ROOT/scripts/local-sync.sh" -m "Sync from the working tree"

# --- Argo CD, and through it everything else ------------------------------------------------------
if $backup; then
  kc create namespace velero --dry-run=client -o yaml | kc apply -f - >/dev/null
  printf '[default]\naws_access_key_id=velero\naws_secret_access_key=%s\n' "$(cat "$STATE/objects-secret")" > "$STATE/credentials-velero"
  kc -n velero create secret generic velero-local-store --from-file=cloud="$STATE/credentials-velero" --dry-run=client -o yaml | kc apply -f - >/dev/null
fi
bash "$ROOT/scripts/lib/bootstrap.sh" local "$LOCAL_REPO_URL" main "$REGISTRY" "$profile" "$backup"

wait_for 900 "every Argo CD application is synced and healthy" bash "$ROOT/scripts/status.sh" --quiet
log "the platform is ready after $((SECONDS - started))s"
cat <<TEXT

  Application   http://sample.localhost:$GATEWAY_PORT
  Argo CD       kubectl --kubeconfig .local/kubeconfig -n argocd port-forward svc/argocd-server 8443:443
                user admin, password: kubectl --kubeconfig .local/kubeconfig -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
  Prometheus    kubectl --kubeconfig .local/kubeconfig -n monitoring port-forward svc/monitoring-prometheus 9090
  Status        scripts/status.sh
  Drills        scripts/drill.sh
TEXT
