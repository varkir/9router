#!/usr/bin/env bash
# Build image 9Router + Headroom lalu upload ke GitHub Packages (ghcr.io/varkir/9router).
# Hanya ada satu tag: latest.
#
#   ./build.sh                          -> build 9Router master + Headroom terbaru, push :latest
#   PUSH=0 ./build.sh                   -> build saja, tanpa upload
#   NINEROUTER_REF=v0.5.109 ./build.sh  -> build tag/branch 9Router tertentu
#   HEADROOM_VERSION=0.44.0 ./build.sh  -> build versi Headroom tertentu
#   ./build.sh --no-cache               -> argumen tambahan diteruskan ke "podman build"
#
# Tag dibuat langsung dengan nama GHCR, sehingga container di server langsung
# memakai hasil build terbaru, juga saat PUSH=0.
#
# Upload butuh login sekali: podman login ghcr.io  (token dengan izin write:packages)
set -euo pipefail

HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

REGISTRY="${REGISTRY:-ghcr.io/varkir}"
IMAGE_NAME="${IMAGE_NAME:-9router}"
PUSH="${PUSH:-1}"
NINEROUTER_REPO="${NINEROUTER_REPO:-https://github.com/decolua/9router}"
NINEROUTER_REF="${NINEROUTER_REF:-}"
IMAGE_SOURCE="${IMAGE_SOURCE:-https://github.com/varkir/9router}"

# Commit upstream yang akan di-build (tag beranotasi -> commit di baliknya).
if [ -n "$NINEROUTER_REF" ]; then
  COMMIT="$(git ls-remote "$NINEROUTER_REPO" "refs/tags/$NINEROUTER_REF^{}" | cut -f1)"
  [ -n "$COMMIT" ] || COMMIT="$(git ls-remote "$NINEROUTER_REPO" "$NINEROUTER_REF" | head -1 | cut -f1)"
else
  COMMIT="$(git ls-remote "$NINEROUTER_REPO" HEAD | cut -f1)"
fi
[ -n "$COMMIT" ] || { echo "Ref '${NINEROUTER_REF:-HEAD}' tidak ditemukan di $NINEROUTER_REPO" >&2; exit 1; }
SHORT="${COMMIT:0:7}"

RAW="${NINEROUTER_REPO/github.com/raw.githubusercontent.com}"
# Versi rilis npm ada di cli/package.json; package.json root sering tertinggal.
VERSION="$(curl -fsSL "$RAW/$COMMIT/cli/package.json" 2>/dev/null || curl -fsSL "$RAW/$COMMIT/package.json")"
VERSION="$(printf '%s' "$VERSION" | sed -n 's/^  "version": "\(.*\)",$/\1/p')"
[ -n "$VERSION" ] || { echo "Gagal membaca versi dari package.json upstream" >&2; exit 1; }

HEADROOM_VERSION="${HEADROOM_VERSION:-$(curl -fsSL https://pypi.org/pypi/headroom-ai/json \
  | python3 -c 'import json,sys; print(json.load(sys.stdin)["info"]["version"])')}"
[ -n "$HEADROOM_VERSION" ] || { echo "Gagal membaca versi headroom-ai dari PyPI" >&2; exit 1; }

IMAGE="$REGISTRY/$IMAGE_NAME:latest"
echo "+ 9router $VERSION (commit $SHORT) + headroom $HEADROOM_VERSION -> $IMAGE" >&2
podman build --format docker \
  --build-arg NINEROUTER_REPO="$NINEROUTER_REPO.git" \
  --build-arg NINEROUTER_REF="$NINEROUTER_REF" \
  --build-arg NINEROUTER_COMMIT="$COMMIT" \
  --build-arg IMAGE_VERSION="$VERSION" \
  --build-arg IMAGE_SOURCE="$IMAGE_SOURCE" \
  --build-arg HEADROOM_VERSION="$HEADROOM_VERSION" \
  -t "$IMAGE" "$@" "$HERE"

if [ "$PUSH" = 1 ]; then
  echo "+ push $IMAGE" >&2
  podman push "$IMAGE"
fi
