#!/usr/bin/env bash
# Keeps the qwen-local model provider's baseUrl pointed at the current
# Windows host IP. WSL2 NAT reassigns this address on restart, so
# 127.0.0.1 from the Windows-side config doesn't work from inside WSL.
set -euo pipefail
export PATH="$PATH:/usr/sbin:/sbin"

CONFIG="$HOME/.openclaw/openclaw.json"
[ -f "$CONFIG" ] || exit 0
command -v jq >/dev/null 2>&1 || exit 0

read -r -a _route_fields <<< "$(ip route show default 2>/dev/null | head -1)"
HOST_IP="${_route_fields[2]:-}"
[ -n "$HOST_IP" ] || exit 0

CURRENT=$(jq -r '.models.providers["openclaw-qwen-local"].baseUrl // empty' "$CONFIG")
NEW="http://${HOST_IP}:8000/v1"
[ "$CURRENT" = "$NEW" ] && exit 0

tmp=$(mktemp)
jq --arg url "$NEW" \
  '.models.providers["openclaw-qwen-local"].baseUrl = $url' \
  "$CONFIG" > "$tmp" && mv "$tmp" "$CONFIG"
