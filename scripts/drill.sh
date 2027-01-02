#!/usr/bin/env bash
# Practices failures on the local platform and measures what happens. Each drill prints PASS or
# FAIL and writes a report with real times to .local/reports/.
#
#   scripts/drill.sh NAME
#
#   fault-alert        an injected fault fires the fast burn alert                 (milestone 3)
#   bad-release        a broken release is aborted under load, then reverted       (milestone 4)
#   quiet-release      a release without traffic waits instead of being promoted   (milestone 4)
#   unsigned-image     an unsigned image is rejected                               (milestone 5)
#   rotate-secret      a new secret value reaches the app without a restart        (milestone 7)
#   restore            a deleted namespace comes back from a backup                (milestone 7)
#   deleted-namespace  a deleted namespace comes back from Git                     (milestone 8)
#   metrics-down       a release without Prometheus is not promoted                (milestone 8)
#   node-loss          the node container restarts and everything recovers         (milestone 8)
. "$(dirname "$0")/lib/common.sh"
need kubectl node docker git
NS=sample-local
name=${1:-}
[ -n "$name" ] || { sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }
require_cluster
mkdir -p "$STATE/reports"
report="$STATE/reports/$(date +%Y%m%d-%H%M%S)-$name.md"
begin=$SECONDS
note() { printf -- '- %4ss  %s\n' "$((SECONDS - begin))" "$*" | tee -a "$report" >&2; }
finish() {
  local result=$1
  shift
  printf '\nResult: **%s**. %s\n' "$result" "$*" >> "$report"
  log "$result: $* (report: ${report#"$ROOT"/})"
  [ "$result" = PASS ] || exit 1
}
printf '# Drill: %s\n\nStarted %s on context kind-%s, command: `scripts/drill.sh %s`\n\n' "$name" "$(date -Iseconds)" "$CLUSTER" "$name" > "$report"

phase() { kc -n "$NS" get rollout "$1" -o jsonpath='{.status.phase}'; }
weight() { local w; w=$(kc -n "$NS" get rollout "$1" -o jsonpath='{.status.canary.weights.canary.weight}'); echo "${w:-0}"; }
aborted() { [ "$(kc -n "$NS" get rollout sample-api -o jsonpath='{.status.abort}')" = true ]; }
revision() { kc -n "$NS" get rollout sample-api -o jsonpath='{.metadata.annotations.rollout\.argoproj\.io/revision}'; }
healthy() { [ "$(phase sample-api)" = Healthy ]; }
firing() { prom_query "ALERTS{alertname=\"$1\",alertstate=\"firing\"}" | grep "\"$1\"" >/dev/null; }
api_status() { curl -fsS -H 'Host: sample.localhost' "http://127.0.0.1:$GATEWAY_PORT/api/status"; }
api_must_answer() { api_status >/dev/null 2>&1 || die "the API must answer before this drill"; }

load_pid=""
start_load() { node "$ROOT/scripts/load.mjs" "$@" > "$STATE/reports/load.json" & load_pid=$!; }
stop_all() { [ -z "$load_pid" ] || kill "$load_pid" 2>/dev/null || true; }
trap stop_all EXIT

# Changes one environment variable of the API through Git, in the local Git repository only.
set_env_in_git() { # index name value
  local file="$STATE/gitops/workloads/overlays/local/kustomization.yaml"
  grep -q "containers/0/env/$1/name, value: $2 " "$file" || die "$2 is not at position $1"
  sed -i "s|\(containers/0/env/$1/value, value: \)\"[^\"]*\"|\1\"$3\"|" "$file"
  git -C "$STATE/gitops" -c core.autocrlf=false -c user.name=drill -c user.email=drill@example.invalid commit -q -am "Set $2 to $3"
  publish
}
publish() {
  git -C "$STATE/gitops" bundle create -q - main | dk exec -i "$GIT_CONTAINER" sh -c \
    'cat > /tmp/in.bundle && git -C /srv/git/platform.git fetch -q /tmp/in.bundle +main:main && rm /tmp/in.bundle'
}

case "$name" in
  fault-alert)
    firing ApiErrorBudgetBurnFast && die "the alert is already firing: wait until it stops"
    note "sending 20 requests per second, 30% of them with an injected error, to the stable version"
    start_load --rps 20 --duration 420 --fault error --fault-ratio 0.3
    wait_for 400 "ApiErrorBudgetBurnFast fires" firing ApiErrorBudgetBurnFast
    note "ApiErrorBudgetBurnFast is firing"
    firing ApiLatencyHigh && finish FAIL "ApiLatencyHigh fired too, although only errors were injected"
    finish PASS "the correct alert fired, and the latency alert did not"
    ;;
  bad-release)
    healthy || die "the API must be healthy before this drill"
    before=$(revision)
    start_load --rps 20 --duration 420
    note "load is running at 20 requests per second"
    set_env_in_git 2 FAULT_ERROR_RATE 0.5
    note "committed a release that fails half of its requests"
    until [ "$(revision)" != "$before" ]; do [ $((SECONDS - begin)) -lt 240 ] || die "the change did not arrive"; sleep 2; done
    rollout_start=$SECONDS max=0
    note "the rollout started without kubectl apply"
    until aborted; do
      w=$(weight sample-api)
      [ "$w" -le "$max" ] || max=$w
      [ $((SECONDS - rollout_start)) -lt 360 ] || break
      sleep 2
    done
    took=$((SECONDS - rollout_start))
    note "aborted after ${took}s, highest canary weight ${max}%"
    sleep 10
    after=$(weight sample-api)
    note "canary weight is ${after}% again"
    wait_for 300 "ReleaseNotConverged fires while Git still asks for the bad version" firing ReleaseNotConverged
    note "ReleaseNotConverged is firing"
    set_env_in_git 2 FAULT_ERROR_RATE 0
    note "reverted the commit"
    wait_for 300 "the rollout is healthy again" healthy
    note "healthy again"
    wait "$load_pid" || true; load_pid=""
    printf '\nWhat the clients saw:\n\n```json\n%s\n```\n' "$(cat "$STATE/reports/load.json")" >> "$report"
    if [ "$took" -lt 300 ] && [ "$max" -le 10 ] && [ "$after" = 0 ]; then
      finish PASS "aborted in ${took}s with at most ${max}% of traffic exposed"
    else
      finish FAIL "aborted in ${took}s with at most ${max}% of traffic exposed (target: under 300s and 10%)"
    fi
    ;;
  quiet-release)
    healthy || die "the API must be healthy before this drill"
    note "no load is running"
    set_env_in_git 3 FAULT_LATENCY_MS 1
    note "committed a harmless change"
    paused() { kc -n "$NS" get rollout sample-api -o jsonpath='{.status.pauseConditions[*].reason}' | grep Inconclusive >/dev/null; }
    wait_for 420 "the rollout pauses as inconclusive" paused
    note "paused at $(weight sample-api)%, not promoted"
    set_env_in_git 3 FAULT_LATENCY_MS 0
    wait_for 300 "the rollout is healthy again" healthy
    finish PASS "without traffic the release waited for a decision"
    ;;
  unsigned-image)
    image="gitops-platform/api:unsigned-$(date +%s)"
    ref="127.0.0.1:$REGISTRY_PORT/$image"
    printf 'FROM scratch\nLABEL drill=%s\n' "$image" | dk build -q --provenance=false -t "$ref" - >/dev/null
    dk push -q "$ref" >/dev/null
    digest=$(dk inspect --format '{{index .RepoDigests 0}}' "$ref" | sed 's/.*@//')
    dk rmi "$ref" >/dev/null 2>&1 || true
    note "pushed an unsigned image with digest $digest"
    try() { # image
      kc -n "$NS" create --dry-run=server -f - <<YAML 2>&1
apiVersion: v1
kind: Pod
metadata: { name: drill-signature }
spec:
  automountServiceAccountToken: false
  securityContext: { runAsNonRoot: true, runAsUser: 65532, seccompProfile: { type: RuntimeDefault } }
  containers:
    - name: app
      image: $1
      securityContext: { allowPrivilegeEscalation: false, capabilities: { drop: [ALL] } }
      resources: { requests: { cpu: 10m, memory: 16Mi }, limits: { cpu: 100m, memory: 32Mi } }
YAML
    }
    signed=$(grep '^api=' "$STATE/digests.env" | cut -d= -f2)
    good=$(try "$REGISTRY/gitops-platform/api@$signed") || finish FAIL "the signed image was rejected: $good"
    note "the signed image is accepted"
    if bad=$(try "$REGISTRY/gitops-platform/api@$digest"); then finish FAIL "the unsigned image was accepted"; fi
    printf '\n```text\n%s\n```\n' "$bad" >> "$report"
    grep -q require-signed-images <<< "$bad" || finish FAIL "rejected, but not by the signature policy"
    finish PASS "the unsigned image was rejected by require-signed-images"
    ;;
  rotate-secret)
    old=$(api_status | node -p 'JSON.parse(require("fs").readFileSync(0)).secret.revision')
    new="r$(date +%s)"
    pods=$(kc -n "$NS" get pods -l app.kubernetes.io/name=sample-api -o name | sort)
    note "the app uses revision $old"
    kc -n secret-source create secret generic sample-api --from-literal=revision="$new" \
      --from-literal=api-key="$(node -p 'require("crypto").randomBytes(24).toString("hex")')" --dry-run=client -o yaml | kc apply --server-side --force-conflicts -f - >/dev/null
    note "wrote revision $new to the secret store"
    arrived() { api_status | grep "$new" >/dev/null; }
    wait_for 240 "the app reports revision $new" arrived
    [ "$pods" = "$(kc -n "$NS" get pods -l app.kubernetes.io/name=sample-api -o name | sort)" ] || finish FAIL "the pods were replaced"
    finish PASS "the new value arrived after $((SECONDS - begin))s, in the same pods"
    ;;
  restore)
    api_must_answer
    kc -n velero get deployment velero >/dev/null 2>&1 || die "start the platform with: scripts/local-up.sh --with-backup"
    backup="drill-$(date +%s)"
    kc -n "$NS" create configmap drill-marker --from-literal=value="$backup" --dry-run=client -o yaml | kc apply -f - >/dev/null
    note "created an object that exists only in the cluster, not in Git"
    kc apply -f - >/dev/null <<YAML
apiVersion: velero.io/v1
kind: Backup
metadata: { name: $backup, namespace: velero }
spec: { includedNamespaces: [$NS], ttl: 24h }
YAML
    state() { [ "$(kc -n velero get "$1" "$2" -o jsonpath='{.status.phase}')" = Completed ]; }
    wait_for 180 "the backup is complete" state backup "$backup"
    note "backup complete"
    lost=$SECONDS
    kc delete namespace "$NS" --wait=true --timeout=180s >/dev/null
    note "deleted the namespace"
    kc apply -f - >/dev/null <<YAML
apiVersion: velero.io/v1
kind: Restore
metadata: { name: $backup, namespace: velero }
spec: { backupName: $backup, existingResourcePolicy: update }
YAML
    wait_for 240 "the restore is complete" state restore "$backup"
    note "restore complete"
    [ "$(kc -n "$NS" get configmap drill-marker -o jsonpath='{.data.value}')" = "$backup" ] || finish FAIL "the object did not come back"
    wait_for 300 "the API answers" api_status
    kc -n "$NS" delete configmap drill-marker >/dev/null
    finish PASS "recovery took $((SECONDS - lost))s from the deletion to the first answer"
    ;;
  deleted-namespace)
    api_must_answer
    lost=$SECONDS
    kc delete namespace "$NS" --wait=true --timeout=180s >/dev/null
    note "deleted the namespace $NS"
    wait_for 420 "the API answers" api_status
    finish PASS "Argo CD rebuilt the namespace from Git in $((SECONDS - lost))s"
    ;;
  metrics-down)
    healthy || die "the API must be healthy before this drill"
    # Argo CD would repair this at once, so it is done on the pod and not on the configuration.
    start_load --rps 20 --duration 420
    before=$(revision)
    set_env_in_git 3 FAULT_LATENCY_MS 1
    until [ "$(revision)" != "$before" ]; do [ $((SECONDS - begin)) -lt 240 ] || die "the change did not arrive"; sleep 2; done
    note "a harmless release started; now Prometheus is kept down"
    while ! aborted; do
      kc -n monitoring delete pod -l app.kubernetes.io/name=prometheus --grace-period=0 --force >/dev/null 2>&1 || true
      [ "$(phase sample-api)" != Healthy ] || finish FAIL "the release was promoted without measurements"
      [ $((SECONDS - begin)) -lt 480 ] || finish FAIL "the release was neither aborted nor promoted"
      sleep 4
    done
    note "aborted: all traffic is on the stable version"
    set_env_in_git 3 FAULT_LATENCY_MS 0
    wait_for 300 "the rollout is healthy again" healthy
    finish PASS "a release that cannot be measured is not promoted"
    ;;
  node-loss)
    api_must_answer
    node_name=$(kind get nodes --name "$CLUSTER" | head -1)
    lost=$SECONDS
    dk restart "$node_name" >/dev/null
    note "restarted $node_name: every pod of the cluster is gone for a moment"
    wait_for 600 "the API answers" api_status
    note "the API answers"
    wait_for 600 "all applications are healthy" bash "$ROOT/scripts/status.sh" --quiet
    finish PASS "full recovery took $((SECONDS - lost))s. With one local node this is an outage; on EKS the second node keeps serving."
    ;;
  *) die "unknown drill: $name" ;;
esac
