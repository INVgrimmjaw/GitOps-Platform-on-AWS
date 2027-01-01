#!/usr/bin/env bash
# Sets the GitHub repository whose release workflow may sign images. Run once, then commit.
#
#   scripts/configure-repo.sh OWNER/REPO
. "$(dirname "$0")/lib/common.sh"
repo=${1:?usage: configure-repo.sh OWNER/REPO}
[[ $repo =~ ^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$ ]] || die "expected OWNER/REPO"
file="$ROOT/policies/overlays/dev/require-signed-images.yaml"
sed -i "s|https://github.com/[^/]*/[^/]*/.github/workflows/release.yaml|https://github.com/$repo/.github/workflows/release.yaml|" "$file"
grep 'subject:' "$file"
