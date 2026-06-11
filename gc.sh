#!/usr/bin/env bash
# Reclaim disk from deleted/untagged images. distribution only removes manifests on
# delete; the underlying blobs stay until garbage collection runs.
#
# SAFETY: pushes that happen *during* GC can be corrupted. We stop nginx first so no
# external client can push, run GC against the (still-up) registry, then restore access.
# Schedule weekly off-hours (see PRODUCTION.md).
set -euo pipefail
cd "$(dirname "$0")"

CONFIG=/etc/distribution/config.yml

echo "[1/3] cutting off external access (stopping nginx)…"
docker compose stop nginx

echo "[2/3] running garbage collection (--delete-untagged)…"
docker compose exec -T registry registry garbage-collect --delete-untagged "$CONFIG"

echo "[3/3] restoring access (starting nginx)…"
docker compose start nginx

echo "GC complete."
