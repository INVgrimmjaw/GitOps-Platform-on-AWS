#!/bin/sh
# Formats, validates and tests every Terraform configuration. Needs no AWS account: see the
# provider block in the test files. Runs inside the Terraform image (called by validate.sh) or with
# a local terraform.
set -eu
cd "$(dirname "$0")/../infra"
export TF_IN_AUTOMATION=1 TF_INPUT=0 CHECKPOINT_DISABLE=1
terraform fmt -check -recursive -diff

[ $# -gt 0 ] || set -- modules/network modules/registry modules/storage modules/identity modules/cluster bootstrap envs/dev
failed=""
for dir in "$@"; do
  echo "== $dir"
  if [ -n "${TF_DATA_ROOT:-}" ]; then
    TF_DATA_DIR="$TF_DATA_ROOT/$(echo "$dir" | tr / _)"
    export TF_DATA_DIR
  fi
  # Modules have no lock file of their own: they are tested with the provider that envs/dev uses.
  lock=""
  case "$dir" in modules/*) lock=remove; cp envs/dev/.terraform.lock.hcl "$dir/" ;; esac
  (terraform -chdir="$dir" init -backend=false -no-color > /tmp/init.log 2>&1 || { cat /tmp/init.log; exit 1; }) &&
    terraform -chdir="$dir" validate -no-color &&
    terraform -chdir="$dir" test -no-color || failed="$failed $dir"
  [ -z "$lock" ] || rm -f "$dir/.terraform.lock.hcl"
done

[ -z "$failed" ] || { echo "FAILED:$failed"; exit 1; }
echo "terraform: all configurations passed"
