#!/usr/bin/env bash
# Consistent backup of the registry stack (local-disk deployment).
# Brings the stack down briefly so blob storage is quiescent, archives the image
# data + auth config + secrets, then restarts. Keeps the last $RETENTION backups.
# Schedule nightly (see PRODUCTION.md) and copy $BACKUP_ROOT offsite.
set -euo pipefail
cd "$(dirname "$0")"

BACKUP_ROOT="${BACKUP_ROOT:-/backup/registry}"   # put on a SEPARATE disk / offsite mount
RETENTION="${RETENTION:-7}"

ts="$(date +%Y%m%d-%H%M%S)"
dest="${BACKUP_ROOT}/${ts}"
mkdir -p "$dest"

echo "[1/3] stopping stack for a consistent snapshot…"
docker compose down

echo "[2/3] archiving data + config…"
tar czf "${dest}/data.tgz" data
# auth/ holds htpasswd + TLS; .env holds the HTTP secret — back them up too.
tar czf "${dest}/config.tgz" auth .env docker-compose.yml

echo "[3/3] restarting stack…"
docker compose up -d

# prune old backups
ls -1dt "${BACKUP_ROOT}"/*/ 2>/dev/null | tail -n +$((RETENTION+1)) | xargs -r rm -rf

echo "Backup complete: ${dest}"
echo "RESTORE: docker compose down; tar xzf data.tgz; tar xzf config.tgz; docker compose up -d"
