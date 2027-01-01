#!/usr/bin/env bash
# Starts an image with the same restrictions as in the cluster (not root, read-only files, no
# capabilities) and checks that it serves, and that it stops cleanly.
#
#   image-smoke-test.sh IMAGE api|web
set -euo pipefail
image=${1:?image} app=${2:?api or web}
name="smoke-$app-$$"
trap 'docker rm -f "$name" >/dev/null 2>&1 || true' EXIT
fail() { echo "FAIL: $*" >&2; docker logs "$name" >&2 || true; exit 1; }

docker run -d --name "$name" --read-only --cap-drop ALL --security-opt no-new-privileges --user 65532:65532 --memory 192m \
  -e SHUTDOWN_DELAY_MS=200 -p 127.0.0.1::8080 -p 127.0.0.1::9464 "$image" >/dev/null
port() { docker port "$name" "$1/tcp" | head -1 | sed 's/.*://'; }
public="http://127.0.0.1:$(port 8080)" management="http://127.0.0.1:$(port 9464)"

up=false
for _ in $(seq 60); do
  if curl -fsS -o /dev/null "$management/healthz" 2>/dev/null; then up=true; break; fi
  sleep 1
done
$up || fail "not healthy after 60 seconds"

# has TEXT PATTERN: the answer is read completely first. "curl | grep -q" fails at random, because grep
# stops reading at the first match and curl then reports a write error.
has() { grep -q "$2" <<< "$1"; }
get() { curl -fsS "$@"; }
status() { curl -s -o /dev/null -w '%{http_code}' "$1"; }

if [ "$app" = api ]; then
  has "$(get "$public/api/version")" '"name":"sample-api"' || fail "no version"
  has "$(get "$management/readyz")" true || fail "not ready"
  has "$(get "$management/metrics")" 'http_request_duration_seconds_count{method="GET",route="/api/version",status_code="200"}' || fail "no request metrics"
  [ "$(status "$public/metrics")" = 404 ] || fail "metrics are public"
else
  page=$(get "$public/")
  has "$page" '<div id="root">' || fail "no page"
  asset=$(grep -o -m1 '/assets/[^"]*\.js' <<< "$page")
  get -o /dev/null "$public$asset" || fail "no JavaScript"
  [ "$(status "$public/assets/missing.js")" = 404 ] || fail "a missing asset must be a 404"
  has "$(curl -sI "$public/assets/missing.js" | tr '[:upper:]' '[:lower:]')" '^cache-control: no-store' || fail "a missing asset must not be cached"
  has "$(get -I "$public/" | tr '[:upper:]' '[:lower:]')" '^content-security-policy:' || fail "no security headers"
  # Caddy counts a request once for each of its handlers. The canary analysis reads only "subroute",
  # which must count every request exactly once.
  count() { get "$management/metrics" | awk '/^caddy_http_request_duration_seconds_count\{.*handler="subroute".*server="public"/ { n += $NF } END { print n + 0 }'; }
  before=$(count)
  for _ in 1 2 3 4 5; do get -o /dev/null "$public/"; get -o /dev/null "$public$asset"; done
  [ $(($(count) - before)) = 10 ] || fail "10 requests were counted as $(($(count) - before))"
fi

docker stop -t 20 "$name" >/dev/null
code=$(docker inspect -f '{{.State.ExitCode}}' "$name")
[ "$code" = 0 ] || fail "exit code $code after SIGTERM"
echo "PASS: $image"
