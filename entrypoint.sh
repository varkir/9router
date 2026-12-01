#!/bin/sh
# Entrypoint 9Router + Headroom.
#  - Jalan sebagai root  : betulkan kepemilikan /app/data lalu turun ke user node.
#  - Jalan sebagai non-root (mis. --userns=keep-id): langsung jalan, tanpa chown.
#  - Headroom (proxy kompresi, port $HEADROOM_PORT) jalan di background dan
#    dinyalakan ulang bila mati. HEADROOM_ENABLED=0 untuk mematikannya.
set -e

DATA_DIR="${DATA_DIR:-/app/data}"
mkdir -p "$DATA_DIR" "${HOME:-/app/data-home}" 2>/dev/null || true

if [ "$(id -u)" = "0" ]; then
  chown -R node:node "$DATA_DIR" "${HOME:-/app/data-home}" 2>/dev/null || true
  exec setpriv --reuid=node --regid=node --init-groups "$0" "$@"
fi

if [ ! -w "$DATA_DIR" ]; then
  echo "[entrypoint] PERINGATAN: $DATA_DIR tidak bisa ditulis oleh uid $(id -u)." >&2
  echo "[entrypoint] Pakai --userns=keep-id (Linux rootless) atau tambahkan :U pada -v." >&2
fi

if [ "${HEADROOM_ENABLED:-1}" != 0 ]; then
  mkdir -p "${HEADROOM_WORKSPACE_DIR:-$DATA_DIR/headroom}" 2>/dev/null || true
  (
    while :; do
      headroom proxy $HEADROOM_ARGS || true
      echo "[entrypoint] headroom berhenti, start ulang dalam 5 detik" >&2
      sleep 5
    done
  ) &
fi

exec "$@"
