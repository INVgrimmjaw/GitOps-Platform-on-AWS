#!/usr/bin/env bash
# Destroys the dev environment and then searches for anything that could still cost money.
# You run it, not Claude or CI: it asks twice, and terraform asks again.
#
# Order matters. Kubernetes creates EBS volumes that Terraform does not know about. Without the
# cluster nobody deletes them, so they go first.
. "$(dirname "$0")/lib/common.sh"
need aws kubectl terraform node
export STATE="$ROOT/.local/dev"
env="$ROOT/infra/envs/dev"
cluster=$(terraform -chdir="$env" output -raw cluster_name 2>/dev/null || echo gitops-platform-dev)
region=$(terraform -chdir="$env" output -raw region 2>/dev/null || echo ap-south-1)
export KUBE_CONTEXT=$cluster AWS_REGION=$region AWS_PAGER=""

log "account $(aws sts get-caller-identity --query Account --output text), region $region, cluster $cluster"
read -r -p "This deletes the cluster, its images, logs and backups. Type the cluster name to continue: " answer
[ "$answer" = "$cluster" ] || die "cancelled"

if aws eks describe-cluster --name "$cluster" >/dev/null 2>&1; then
  mkdir -p "$STATE"
  aws eks update-kubeconfig --name "$cluster" --alias "$cluster" --kubeconfig "$STATE/kubeconfig" >/dev/null
  log "removing applications, so that nothing recreates what is deleted next"
  # Argo CD must not delete itself before it has deleted the others.
  kc -n argocd patch application argo-cd --type merge -p '{"metadata":{"finalizers":null}}' >/dev/null 2>&1 || true
  kc -n argocd delete application root --wait=true --timeout=15m || die "applications are stuck: see runbooks/cloud-down-stuck.md"
  log "removing volumes"
  kc -n monitoring delete pvc --all --wait=true --timeout=5m
  no_volumes() { [ -z "$(kc get pv -o name)" ]; }
  wait_for 300 "all volumes are deleted" no_volumes
else
  log "the cluster does not exist: skipping the Kubernetes part"
fi

terraform -chdir="$env" init -input=false -backend-config=backend.hcl >/dev/null
terraform -chdir="$env" destroy

log "searching for leftovers in $region"
left=0
check() { # description, aws arguments...
  local what=$1 found
  shift
  found=$(aws "$@" --output text) || die "could not check: $what"
  if [ -n "$found" ] && [ "$found" != None ]; then left=1; printf '  LEFT  %s: %s\n' "$what" "$found"; else printf '  none  %s\n' "$what"; fi
}
tag=Name=tag:project,Values=gitops-platform
owned="Name=tag-key,Values=kubernetes.io/cluster/$cluster"
check "EKS cluster" eks list-clusters --query "clusters[?@=='$cluster']"
check "instances" ec2 describe-instances --filters "$tag" Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId'
check "volumes (by tag)" ec2 describe-volumes --filters "$tag" --query 'Volumes[].VolumeId'
check "volumes (by cluster)" ec2 describe-volumes --filters "$owned" --query 'Volumes[].VolumeId'
check "snapshots" ec2 describe-snapshots --owner-ids self --filters Name=tag-key,Values=velero.io/backup --query 'Snapshots[].SnapshotId'
check "NAT gateways" ec2 describe-nat-gateways --filter "$tag" Name=state,Values=pending,available --query 'NatGateways[].NatGatewayId'
check "public addresses" ec2 describe-addresses --filters "$tag" --query 'Addresses[].PublicIp'
check "load balancers" resourcegroupstaggingapi get-resources --resource-type-filters elasticloadbalancing --tag-filters "Key=kubernetes.io/cluster/$cluster" --query 'ResourceTagMappingList[].ResourceARN'
check "image repositories" ecr describe-repositories --query "repositories[?starts_with(repositoryName,'gitops-platform/')].repositoryName"
check "secrets" secretsmanager list-secrets --filters Key=name,Values=gitops-platform/ --query 'SecretList[].Name'

[ "$left" = 0 ] || die "delete the resources marked LEFT: they are billed"
log "nothing billable is left, except the state bucket and its KMS key (infra/bootstrap, about 1 USD a month)"
