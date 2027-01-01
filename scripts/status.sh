#!/usr/bin/env bash
# Shows every Argo CD application and rollout. Exit code 0 only if all are synced and healthy.
. "$(dirname "$0")/lib/common.sh"
require_cluster
apps=$(kc -n argocd get applications -o json)
if [ "${1:-}" != --quiet ]; then
  kc -n argocd get applications -o custom-columns='APPLICATION:.metadata.name,SYNC:.status.sync.status,HEALTH:.status.health.status,REVISION:.status.sync.revision'
  kc get rollouts -A -o custom-columns='NAMESPACE:.metadata.namespace,ROLLOUT:.metadata.name,PHASE:.status.phase,WEIGHT:.status.canary.weights.canary.weight,MESSAGE:.status.message' 2>/dev/null || true
fi
node -e '
  const items = JSON.parse(require("fs").readFileSync(0, "utf8")).items;
  const bad = items.filter((a) => a.status?.sync?.status !== "Synced" || a.status?.health?.status !== "Healthy");
  process.exit(items.some((a) => a.metadata.name === "sample-app") && bad.length === 0 ? 0 : 1);
' <<< "$apps"
