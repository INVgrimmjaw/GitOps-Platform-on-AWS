#!/usr/bin/env bash
# Writes image digests into an overlay. The only code that changes them, locally and in CI.
#
#   scripts/set-digest.sh FILE api=sha256:... web=sha256:...
set -euo pipefail
file=${1:?usage: set-digest.sh FILE app=digest...}
shift
for pair in "$@"; do
  app=${pair%%=*} digest=${pair#*=}
  [[ $digest =~ ^sha256:[a-f0-9]{64}$ ]] || { echo "not a digest: $digest" >&2; exit 1; }
  grep -q "name: sample-$app, digest: sha256:" "$file" || { echo "sample-$app not found in $file" >&2; exit 1; }
  sed -i "s|\(name: sample-$app, digest: \)sha256:[a-f0-9]*|\1$digest|" "$file"
done
