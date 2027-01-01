#!/usr/bin/env bash
# Creates a plan for the dev environment and shows a summary. It never applies anything: read
# docs/cost-estimate.md and the plan, then run the printed command yourself.
. "$(dirname "$0")/lib/common.sh"
need terraform node
env="$ROOT/infra/envs/dev"
[ -f "$env/backend.hcl" ] || die "infra/envs/dev/backend.hcl is missing: see docs/aws-setup.md, step 2"
[ -f "$env/terraform.tfvars" ] || die "infra/envs/dev/terraform.tfvars is missing: copy the example file"

terraform -chdir="$env" init -input=false -backend-config=backend.hcl
terraform -chdir="$env" plan -input=false -out=tfplan
terraform -chdir="$env" show -json tfplan | node "$ROOT/scripts/lib/plan-summary.mjs"
log "Full plan:  terraform -chdir=infra/envs/dev show tfplan"
log "To create:  terraform -chdir=infra/envs/dev apply tfplan      (this starts the costs)"
