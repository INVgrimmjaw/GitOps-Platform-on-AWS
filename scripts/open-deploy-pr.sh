#!/usr/bin/env bash
# Used by the release and promote workflows: commits the changed digests and opens a pull request.
#
#   open-deploy-pr.sh ENVIRONMENT ID BODY
set -euo pipefail
env=${1:?environment} id=${2:?id} body=${3:?body}
branch="deploy/$env-$id"
if git diff --quiet; then echo "$env already uses these digests"; exit 0; fi
# In the name of the person who started the workflow, so that no bot appears as a contributor.
git config user.name "${GITHUB_ACTOR:?}"
git config user.email "${GITHUB_ACTOR_ID:?}+$GITHUB_ACTOR@users.noreply.github.com"
git switch -c "$branch"
git commit -am "Deploy $id to $env"
git push origin "$branch"
gh pr create --base main --head "$branch" --title "Deploy $id to $env" --body "$body"
gh workflow run ci.yaml --ref "$branch"
