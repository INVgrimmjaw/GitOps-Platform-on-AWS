#!/usr/bin/env bash
# After "terraform apply": installs Argo CD on the EKS cluster and points it at GitHub. From then on
# the cluster follows Git, exactly like the local one.
#
#   scripts/cloud-bootstrap.sh https://github.com/OWNER/REPO.git [REVISION]
. "$(dirname "$0")/lib/common.sh"
need aws kubectl terraform node
repo=${1:?usage: cloud-bootstrap.sh REPO_URL [REVISION]}
revision=${2:-main}
if grep -rq 'your-github-name' "$ROOT/policies/overlays/dev"; then die "run scripts/configure-repo.sh OWNER/REPO first, then commit and push"; fi

out() { terraform -chdir="$ROOT/infra/envs/dev" output -json "$1" | node -p "$2"; }
cluster=$(out cluster_name 'JSON.parse(require("fs").readFileSync(0))')
region=$(out region 'JSON.parse(require("fs").readFileSync(0))')
registry=$(out repository_urls 'JSON.parse(require("fs").readFileSync(0)).api.split("/")[0]')
logs=$(out bucket_names 'JSON.parse(require("fs").readFileSync(0)).logs')
backups=$(out bucket_names 'JSON.parse(require("fs").readFileSync(0)).backups')

export STATE="$ROOT/.local/dev"
mkdir -p "$STATE"
aws eks update-kubeconfig --name "$cluster" --region "$region" --alias "$cluster" --kubeconfig "$STATE/kubeconfig" >/dev/null
export KUBE_CONTEXT=$cluster
log "account $(aws sts get-caller-identity --query Account --output text), cluster $cluster, region $region"
read -r -p "Install Argo CD there? Type the cluster name to continue: " answer
[ "$answer" = "$cluster" ] || die "cancelled"

bash "$ROOT/scripts/lib/bootstrap.sh" dev "$repo" "$revision" "$registry" full false \
  "aws.region=$region" "aws.logsBucket=$logs" "aws.backupsBucket=$backups"
log "done. Watch it with: kubectl --kubeconfig .local/dev/kubeconfig -n argocd get applications -w"
