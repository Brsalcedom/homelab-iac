#!/usr/bin/env bash
# Starts the Traefik of a Compose stack without network and fails if it didn't
# load every router and service in traefik/dynamic/. Needs docker, yq and jq.
#
#   traefik-validate.sh docker/compose/lxc-core
set -euo pipefail

stack=$(realpath "$1")
image=$(yq '.services.traefik.image' "$stack/compose.yaml")
tmp=$(mktemp -d)
container=""
trap 'rm -rf "$tmp"; [ -z "$container" ] || docker rm -f "$container" >/dev/null' EXIT

# Without network it can't ask Let's Encrypt for certificates.
container=$(docker run -d --network none \
  -e CF_DNS_API_TOKEN=validate \
  -v "$stack/traefik:/etc/traefik:ro" --tmpfs /acme "$image")

api() {
  docker exec "$container" wget -q -T 5 -O - --no-check-certificate \
    --header "Host: traefik.home.cervant.net" "https://127.0.0.1/api/$1?per_page=1000"
}

fail() {
  echo "[ERROR] $1"
  docker logs "$container" 2>&1 | grep -E 'ERR|FTL|rror' | grep -v -i acme || true
  exit 1
}

ready=false
for _ in $(seq 15); do
  if api version >/dev/null 2>&1; then ready=true; break; fi
  sleep 1
done
$ready || fail "Traefik didn't start, or didn't load the files in dynamic/"

for kind in routers services; do
  yq -N ".http.$kind // {} | keys | .[]" "$stack"/traefik/dynamic/*.yaml | sort > "$tmp/want"
  api "http/$kind" > "$tmp/api.json"
  jq -r '.[] | select(.provider == "file" and .status == "enabled") | .name | sub("@file$"; "")' \
    "$tmp/api.json" | sort > "$tmp/got"

  if ! diff "$tmp/want" "$tmp/got"; then
    jq -r '.[] | select(.error) | "\(.name): \(.error | if type == "array" then join("; ") else . end)"' "$tmp/api.json"
    fail "Traefik didn't load the $kind above (< in the files, > loaded)"
  fi
  echo "[INFO] $(wc -l < "$tmp/got") $kind loaded"
done
