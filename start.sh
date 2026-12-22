#!/bin/sh
# Runtime entry: inject secrets from env, render configs, start three components.
# Required env: VLESS_UUID, FEED_TOKEN. Optional: PORT (default 8080),
# PUBLIC_DOMAIN (for subscription feed generation; falls back to RENDER_EXTERNAL_HOSTNAME),
# FEED_SOURCE, FIRST_REFRESH_DELAY, REFRESH_SECONDS.
set -eu

: "${VLESS_UUID:?VLESS_UUID env is required}"
: "${FEED_TOKEN:?FEED_TOKEN env is required}"
PORT="${PORT:-8080}"
APP_DIR="${APP_DIR:-/etc/app}"
BIN_DIR="${BIN_DIR:-/usr/local/bin}"
RUN_DIR="${RUN_DIR:-/tmp}"
mkdir -p "$RUN_DIR/lists" "$RUN_DIR/feed"

# Render configs from templates (placeholders only in repo; real values from env)
sed -e "s/__VLESS_UUID__/${VLESS_UUID}/g" -e "s#/tmp/lists#${RUN_DIR}/lists#g" \
    "$APP_DIR/templates/core.yaml.tmpl" > "$RUN_DIR/core.yaml"
sed -e "s/__FEED_TOKEN__/${FEED_TOKEN}/g" -e "s/__PORT__/${PORT}/g" \
    -e "s#root \* /etc/app/feed#root * ${RUN_DIR}/feed#" \
    "$APP_DIR/templates/edge.conf.tmpl" > "$RUN_DIR/edge.conf"

# Seeds: copy build-time seeds; empty country file is fine (refresh fills later)
for cc in jp kr us ca; do
  if [ -f "$APP_DIR/seeds/$cc.yaml" ]; then
    cp "$APP_DIR/seeds/$cc.yaml" "$RUN_DIR/lists/$cc.yaml"
  else
    printf 'proxies: []\n' > "$RUN_DIR/lists/$cc.yaml"
  fi
done

# Subscription feed (base64 vless links). Domain from PUBLIC_DOMAIN or Render hostname.
DOMAIN="${PUBLIC_DOMAIN:-${RENDER_EXTERNAL_HOSTNAME:-}}"
if [ -n "$DOMAIN" ]; then
  : > "$RUN_DIR/feed/plain.txt"
  for cc in JP KR US CA; do
    lc=$(printf '%s' "$cc" | tr 'A-Z' 'a-z')
    printf 'vless://%s@%s:443?encryption=none&security=tls&sni=%s&fp=chrome&type=ws&host=%s&path=%%2Fch%%2F%s#%s-Home\n' \
      "$VLESS_UUID" "$DOMAIN" "$DOMAIN" "$DOMAIN" "$lc" "$cc" >> "$RUN_DIR/feed/plain.txt"
  done
  base64 < "$RUN_DIR/feed/plain.txt" | tr -d '\n' > "$RUN_DIR/feed/list.txt"
  rm -f "$RUN_DIR/feed/plain.txt"
else
  printf 'feed pending domain\n' > "$RUN_DIR/feed/list.txt"
fi

export LIST_DIR="$RUN_DIR/lists"
export SEED_DIR="$APP_DIR/seeds"
export FIRST_REFRESH_DELAY="${FIRST_REFRESH_DELAY:-60}"

"$BIN_DIR/core" -d "$RUN_DIR" -f "$RUN_DIR/core.yaml" &
"$BIN_DIR/refresh" &
exec "$BIN_DIR/edge" run --config "$RUN_DIR/edge.conf" --adapter caddyfile
