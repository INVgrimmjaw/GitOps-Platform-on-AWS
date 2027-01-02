#!/usr/bin/env bash
# The local version of the release workflow: build, push, sign, then hand the digests to Git.
#
#   scripts/local-release.sh [--no-sync] VERSION
. "$(dirname "$0")/lib/common.sh"
need docker node

sync=true
if [ "${1:-}" = --no-sync ]; then sync=false; shift; fi
version=${1:?usage: local-release.sh [--no-sync] VERSION}
commit=$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo local)
running "$REGISTRY_CONTAINER" || die "the local registry is not running: run scripts/local-up.sh first"

cosign() { # the keys stay in .local, which Git ignores
  # As root: Docker resets the owner of an empty volume, so the default user could not write the key.
  dk run --rm --user 0:0 --network kind -e COSIGN_PASSWORD="$(cat "$STATE/cosign/password")" -v gitops-platform-cosign:/keys -w /keys "$COSIGN_IMAGE" "$@"
}
if [ ! -f "$STATE/cosign/cosign.pub" ]; then
  log "creating a signing key for this computer"
  mkdir -p "$STATE/cosign"
  node -p 'require("crypto").randomBytes(24).toString("hex")' > "$STATE/cosign/password"
  dk volume rm gitops-platform-cosign >/dev/null 2>&1 || true
  cosign generate-key-pair >/dev/null
  # An empty signing configuration: nothing about local images goes to the public transparency log.
  cosign signing-config create --out /keys/signing-config.json
  dk run --rm --user 0:0 -v gitops-platform-cosign:/keys --entrypoint cat "$HELM_IMAGE" /keys/cosign.pub > "$STATE/cosign/cosign.pub"
fi

: > "$STATE/digests.env.new"
for app in api web; do
  ref="127.0.0.1:$REGISTRY_PORT/gitops-platform/$app:$version"
  log "building $app $version"
  (cd "$ROOT/app/$app" && dk build -q --provenance=false -t "$ref" --build-arg APP_VERSION="$version" --build-arg APP_COMMIT="$commit" .) >/dev/null
  dk push -q "$ref" >/dev/null
  digest=$(dk inspect --format '{{index .RepoDigests 0}}' "$ref" | sed 's/.*@//')
  cosign sign --yes --key /keys/cosign.key --signing-config /keys/signing-config.json --allow-http-registry "$REGISTRY/gitops-platform/$app@$digest" >/dev/null
  echo "$app=$digest" >> "$STATE/digests.env.new"
  log "signed $app@$digest"
done
mv "$STATE/digests.env.new" "$STATE/digests.env"
if $sync; then bash "$ROOT/scripts/local-sync.sh" -m "Release $version"; fi
