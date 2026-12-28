#!/bin/sh
set -eu

METRICS_ADDR="${TUNNEL_METRICS_ADDR:-127.0.0.1:2000}"
TARGET_URL="${TUNNEL_TARGET_URL:-http://api:8000}"

if [ -n "${CLOUDFLARE_TUNNEL_TOKEN:-}" ]; then
  echo "[ember-tunnel] Starting named Cloudflare Tunnel to ${TARGET_URL}..."
  export TUNNEL_TOKEN="${CLOUDFLARE_TUNNEL_TOKEN}"
  unset CLOUDFLARE_TUNNEL_TOKEN
  exec cloudflared tunnel --no-autoupdate --metrics "${METRICS_ADDR}" run
fi

echo "[ember-tunnel] Starting outbound HTTPS Cloudflare Quick Tunnel to ${TARGET_URL}..."
exec cloudflared tunnel --no-autoupdate --metrics "${METRICS_ADDR}" --url "${TARGET_URL}"
