#!/usr/bin/env bash
# Update 9Router + Headroom dalam satu perintah: backup, build, ganti container, cek kesehatan.
# Tidak meng-upload ke GHCR; jalankan ./build.sh sesudahnya bila perlu.
#
#   ./update.sh                                            -> 9Router master + Headroom terbaru
#   NINEROUTER_REF=v0.5.109 HEADROOM_VERSION=0.43.0 ./update.sh  -> rollback ke versi lama
set -euo pipefail

HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
cd "$HERE"

BACKUP="$HOME/9router-backup-$(date +%F-%H%M).tar.gz"
echo "+ backup data/ + .env -> $BACKUP" >&2
(umask 077; tar czf "$BACKUP" data .env)

# Container lama tetap jalan bila build gagal (set -e).
PUSH=0 ./build.sh --pull "$@"

echo "+ ganti container 9router" >&2
podman rm -f 9router >/dev/null
# Harus sama dengan perintah run kanonik di README.md bagian 1.
podman run -d --name 9router --network varkir --ip 10.20.0.13 -p 20128:20128 \
  --userns=keep-id --env-file /mnt/varkir/Podman/9router/.env \
  -v /mnt/varkir/Podman/9router/data:/app/data:Z \
  --restart always ghcr.io/varkir/9router:latest >/dev/null

headroom_ok() {
  [ "$(podman exec 9router printenv HEADROOM_ENABLED 2>/dev/null || true)" = 0 ] ||
    podman exec 9router wget -qO- http://127.0.0.1:8787/readyz >/dev/null 2>&1
}

echo "+ tunggu 9Router dan Headroom siap (maks 120 detik)" >&2
for _ in $(seq 60); do
  if curl -sf http://localhost:20128/api/health >/dev/null && headroom_ok; then
    podman inspect 9router --format \
      'OK: 9router {{index .Config.Labels "org.opencontainers.image.version"}}, headroom {{index .Config.Labels "io.github.varkir.headroom.version"}}' >&2
    podman image prune -f >/dev/null
    exit 0
  fi
  sleep 2
done

echo "GAGAL: 9Router/Headroom belum sehat setelah 120 detik. Log terakhir:" >&2
podman logs --tail 50 9router >&2
echo "Rollback: NINEROUTER_REF=<versi lama> HEADROOM_VERSION=<versi lama> ./update.sh; data: $BACKUP" >&2
exit 1
