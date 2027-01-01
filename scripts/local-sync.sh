#!/usr/bin/env bash
# Publishes platform/, workloads/ and policies/ from the working tree to the local Git repository
# that Argo CD watches. This is the "git push" of the local platform. Your own repository is not
# touched: no commit, no branch, no changed file.
#
#   scripts/local-sync.sh [-m MESSAGE]
. "$(dirname "$0")/lib/common.sh"
need docker git
message="Sync from the working tree"
[ "${1:-}" != -m ] || message=${2:?message}
running "$GIT_CONTAINER" || die "the local Git server is not running: run scripts/local-up.sh first"
[ -f "$STATE/digests.env" ] || die "no images yet: run scripts/local-release.sh first"

repo="$STATE/gitops"
git_local() { git -C "$repo" -c core.autocrlf=false -c core.safecrlf=false -c user.name=local-sync -c user.email=local-sync@example.invalid "$@"; }
[ -d "$repo/.git" ] || git init -q --initial-branch=main "$repo"
for dir in platform workloads policies; do
  rm -rf "${repo:?}/$dir"
  cp -r "$ROOT/$dir" "$repo/$dir"
done
# shellcheck disable=SC2046  # one argument for each line
bash "$ROOT/scripts/set-digest.sh" "$repo/workloads/overlays/local/kustomization.yaml" $(cat "$STATE/digests.env")

git_local add -A
if git_local diff --cached --quiet; then
  log "nothing changed"
else
  git_local commit -q -m "$message"
fi
git_local bundle create -q - main | dk exec -i "$GIT_CONTAINER" sh -c \
  'cat > /tmp/in.bundle && git -C /srv/git/platform.git fetch -q /tmp/in.bundle +main:main && rm /tmp/in.bundle'
log "Git is at $(git_local rev-parse --short HEAD): $(git_local log -1 --format=%s). Argo CD checks every minute."
