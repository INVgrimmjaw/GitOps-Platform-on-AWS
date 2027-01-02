#!/usr/bin/env bash
# Checks everything except the two applications. The same script runs in CI. Needs only Docker,
# kubectl and Node.js: all other tools run in pinned containers.
#
#   scripts/validate.sh                     all checks
#   scripts/validate.sh alerts policies     only these
#
# Checks: scripts workflows manifests policies alerts terraform security
. "$(dirname "$0")/lib/common.sh"
need docker kubectl node tar
cd "$ROOT" || exit 1
out=.local/validate # relative, so that in_container can copy it
if [ "${1:-}" != --one ]; then rm -rf "$out"; fi
mkdir -p "$out"

# in_container IMAGE ENTRYPOINT "PATHS..." ARGS...   runs a tool on a copy of the given paths in /w.
# A copy and not a mount: it also works with a remote Docker and with images that have no shell.
in_container() {
  local image=$1 entrypoint=$2 paths=$3 id code=0
  shift 3
  id=$(dk create -w /w -v gitops-platform-tool-cache:/cache ${entrypoint:+--entrypoint "$entrypoint"} "$image" "$@")
  # shellcheck disable=SC2086  # a list of paths
  tar cf - --exclude=node_modules --exclude=dist --exclude=.terraform --transform 's,^,w/,' $paths | dk cp - "$id:/" >/dev/null
  dk start -a "$id" || code=$?
  dk rm -f "$id" >/dev/null
  return "$code"
}

render() { # environment, extra values file
  local env=$1 extra=${2:-}
  in_container "$HELM_IMAGE" "" platform template apps platform/apps -f "platform/apps/values-$env.yaml" ${extra:+-f "platform/apps/$extra"} \
    --set repoURL=https://example.com/platform.git --set env="$env" --set imageRegistry=registry.example.com \
    --set aws.region=ap-south-1 --set aws.logsBucket=logs --set aws.backupsBucket=backups --set apps.velero.enabled=true
}

check_scripts() {
  in_container "$SHELLCHECK_IMAGE" "" scripts -x -P scripts/lib -S warning scripts/*.sh scripts/lib/*.sh
  for file in scripts/*.mjs scripts/lib/*.mjs; do node --check "$file"; done
}

check_workflows() {
  in_container "$ACTIONLINT_IMAGE" "" .github -no-color .github/workflows/ci.yaml .github/workflows/release.yaml .github/workflows/promote.yaml
  ! grep -nE 'uses: [^ ]+@' -r .github/workflows | grep -vE '@[0-9a-f]{40} # v' || die "pin every action to a commit"
}

check_manifests() {
  for env in local dev prod; do
    kubectl kustomize "workloads/overlays/$env" > "$out/workloads-$env.yaml"
  done
  for env in local dev; do
    kubectl kustomize "policies/overlays/$env" > "$out/policies-$env.yaml"
    kubectl kustomize "platform/secrets/$env" > "$out/secrets-$env.yaml"
    render "$env" > "$out/apps-$env.yaml"
    node scripts/lib/charts.mjs < "$out/apps-$env.yaml" > "$out/charts-$env.txt"
  done
  render local values-local-lite.yaml > "$out/apps-local-lite.yaml"
  kubectl kustomize platform/monitoring > "$out/monitoring.yaml"
  kubectl kustomize platform/storage > "$out/storage.yaml"
  ! grep -lE '[0-9]{12}\.dkr\.ecr' -r platform workloads policies || die "an account ID is in Git"
  grep -q 'APP_ENV' "$out/workloads-prod.yaml" && ! grep -A1 'name: FAULT_INJECTION_ENABLED' "$out/workloads-prod.yaml" | grep '"true"' >/dev/null || die "fault injection is enabled in prod"

  # Render every chart with the real values: a wrong key or type stops here and not in the cluster.
  # shellcheck disable=SC2016  # expanded inside the container
  in_container "$HELM_IMAGE" sh "platform $out" -c '
    set -eu
    export HELM_CACHE_HOME=/cache/helm
    failed=""
    for env in local dev; do
      while IFS="|" read -r name repo chart version namespace parameters; do
        set --
        for p in $parameters; do set -- "$@" --set-string "$p"; done
        helm template "$name" "$chart" --repo "$repo" --version "$version" --namespace "$namespace" --kube-version 1.37.0 \
          -f "platform/values/$name/base.yaml" -f "platform/values/$name/$env.yaml" "$@" \
          --api-versions monitoring.coreos.com/v1 > "/tmp/$env-$name.yaml" || { failed="$failed $env/$name"; continue; }
        echo "---"; cat "/tmp/$env-$name.yaml"
        echo "ok $env $name $version" >&2
      done < ".local/validate/charts-$env.txt"
    done
    [ -z "$failed" ] || { echo "charts that do not render:$failed" >&2; exit 1; }' > "$out/charts.yaml"

  # Alertmanager does not start with an invalid configuration, for example an undefined receiver.
  grep -m1 'alertmanager.yaml: ' "$out/charts.yaml" | sed 's/.*alertmanager.yaml: *"\{0,1\}\([^"]*\).*/\1/' | base64 -d > "$out/alertmanager.yaml"
  in_container "$ALERTMANAGER_IMAGE" /bin/amtool "$out/alertmanager.yaml" check-config "$out/alertmanager.yaml"

  # The collector does not start if its edition lacks a component that the configuration uses.
  awk '/^  relay: \|/ { found = 1; next } found && !/^    / { exit } found { print substr($0, 5) }' "$out/charts.yaml" |
    sed -E 's/\$\{env:[A-Z0-9_]+\}/127.0.0.1/; s/node_from_env_var: .*/node: example/' > "$out/collector.yaml"
  in_container "$COLLECTOR_IMAGE" /otelcol-contrib "$out/collector.yaml" validate --config="$out/collector.yaml"

  # Compare with the schemas of Kubernetes and of each custom resource.
  for file in "$out"/{workloads,policies,secrets,apps}-*.yaml "$out/monitoring.yaml" "$out/storage.yaml"; do echo "---"; cat "$file"; done |
    dk run --rm -i "$KUBECONFORM_IMAGE" -strict -summary -output text \
      -schema-location default \
      -schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json' -
}

check_policies() {
  in_container "$KYVERNO_CLI_IMAGE" "" policies test policies/tests --detailed-results
}

check_alerts() {
  mkdir -p "$out/prom"
  cp platform/monitoring/tests/*.yaml "$out/prom/"
  for file in platform/monitoring/rules/*.yaml; do
    # The rules are the "spec" of the PrometheusRule object.
    sed -n '/^spec:/,$p' "$file" | tail -n +2 | sed 's/^  //' > "$out/prom/$(basename "$file")"
  done
  node scripts/lib/analysis-tests.mjs workloads/base/api/analysis.yaml workloads/base/web/analysis.yaml > "$out/prom/analysis-tests.yaml"
  for runbook in $(grep -ho 'runbooks/[a-z-]*\.md' platform/monitoring/rules/*.yaml | sort -u); do
    [ -f "$runbook" ] || die "missing $runbook"
  done
  for json in platform/monitoring/dashboards/*.json; do node -e 'JSON.parse(require("fs").readFileSync(process.argv[1]))' "$json"; done
  in_container "$PROMETHEUS_IMAGE" sh "$out/prom" -c '
    cd .local/validate/prom &&
    promtool check rules api-slo.yaml delivery.yaml platform.yaml &&
    printf "%s\n" alerts.yaml backup-age.yaml analysis-tests.yaml | xargs -n 1 -P 3 promtool test rules'
}

check_terraform() {
  # shellcheck disable=SC2016
  in_container "$TERRAFORM_IMAGE" sh "infra scripts" -c '
    export TF_PLUGIN_CACHE_DIR=/cache/terraform TF_PLUGIN_CACHE_MAY_BREAK_DEPENDENCY_LOCK_FILE=1 TF_DATA_ROOT=/tmp/data
    mkdir -p "$TF_PLUGIN_CACHE_DIR" "$TF_DATA_ROOT" && sh scripts/tf-test.sh'
}

check_security() { # without the test pods: most of them are insecure on purpose
  in_container "$TRIVY_IMAGE" "" "app infra workloads platform policies scripts docs README.md" \
    fs --skip-files policies/tests/pods.yaml --scanners misconfig,secret --severity HIGH,CRITICAL --exit-code 1 --cache-dir /cache/trivy --quiet .
}

if [ "${1:-}" = --one ]; then "check_${2:?}"; exit 0; fi
checks=("$@")
[ ${#checks[@]} -gt 0 ] || checks=(scripts workflows manifests policies alerts terraform security)
failed=()
for check in "${checks[@]}"; do
  log "$check"
  # Its own process, because bash ignores "set -e" inside an "if". With a plain function call, an
  # error in the middle of a check would be lost.
  if "$BASH" "$0" --one "$check"; then log "$check: passed"; else failed+=("$check"); fi
done
[ ${#failed[@]} -eq 0 ] || die "failed: ${failed[*]}"
log "all checks passed: ${checks[*]}"
