# Production runbook — Docker Compose registry (on-prem / Proxmox)

Hardened version of the `nginx + joxit UI + distribution` stack for a single Proxmox VM.
Local-disk storage, nightly backups, per-user basic-auth.

## What "production" adds over the dev setup

| Concern | How it's handled |
|---|---|
| Reproducible images | pinned by **digest** in `docker-compose.yml` |
| Crash/reboot recovery | `restart: unless-stopped` + healthchecks + ordered startup |
| Log disk fill | json-file rotation (10 MB × 5 per container) |
| Upload state | stable `REGISTRY_HTTP_SECRET` from `.env` |
| TLS | internal CA cert (`gen-internal-cert.sh`) |
| Auth | per-user `htpasswd`, basic-auth at nginx |
| **Disk reclamation** | `gc.sh` — distribution does NOT free blob space on delete |
| Backups | `backup.sh` + cron, offsite copy |
| Boot control | optional `registry.service` |

> Trade-off vs Harbor: no built-in RBAC/robot-accounts or vulnerability scanning.

## 1. VM + prerequisites
- Ubuntu 22.04/24.04, 2 vCPU / 4 GB / small OS disk.
- **Mount a dedicated, monitored disk** and bind it where `./data` lives (image blobs grow here).
- Install Docker Engine + Compose v2, `openssl`. `sudo systemctl enable docker`.
- Put this repo at e.g. `/opt/yeedu-registry`.

## 2. Hostname + TLS
1. Give the VM a stable FQDN (e.g. `registry.yeedu.local`) in internal DNS (or `/etc/hosts` on clients).
2. Set the same name as `server_name` in `auth/nginx.conf`.
3. Issue the cert:
   ```bash
   ./gen-internal-cert.sh registry.yeedu.local 10.0.0.20   # fqdn [ip]
   ```
4. Trust the CA on **every** docker client (else push fails with x509):
   ```bash
   sudo mkdir -p /etc/docker/certs.d/registry.yeedu.local:5043
   sudo cp auth/ca.crt /etc/docker/certs.d/registry.yeedu.local:5043/ca.crt
   ```

## 3. Secrets + users
- `.env` holds a generated `REGISTRY_HTTP_SECRET` (gitignored). Keep it safe; if lost, in-flight uploads break but stored images are fine.
- Replace the single shared login with **per-user** credentials:
  ```bash
  docker run --rm --entrypoint htpasswd httpd:2 -Bbn alice 'StrongPass' >> auth/nginx.htpasswd
  docker compose restart nginx
  ```
- Rotate/remove the original `yeedu` password once real users exist. Delete `auth/registry-password.txt` in production.

## 4. Launch
```bash
docker compose up -d
docker compose ps          # all three should be (healthy)
```
Optional boot control: `sudo cp registry.service /etc/systemd/system/ && sudo systemctl enable --now registry`.

## 5. Garbage collection (do not skip)
Deleting a tag in the UI only removes the manifest — disk isn't reclaimed until GC runs.
```bash
./gc.sh        # stops nginx (blocks pushes), GCs, restarts nginx
```
Schedule weekly off-hours:
```bash
sudo crontab -e
0 3 * * 0  cd /opt/yeedu-registry && ./gc.sh >> /var/log/registry-gc.log 2>&1
```

## 6. Backups
```bash
sudo crontab -e
30 2 * * *  cd /opt/yeedu-registry && BACKUP_ROOT=/backup/registry ./backup.sh >> /var/log/registry-backup.log 2>&1
```
- `backup.sh` stops the stack briefly for a consistent snapshot, archives `data/` + `auth/` + `.env`, keeps 7 days.
- **Copy `/backup/registry` offsite** (rsync / Proxmox Backup Server). Test a restore on a scratch VM.

## 7. Hardening checklist
- **Firewall:** expose only TCP **5043**. `registry` and `ui` ports are already unpublished (internal network only).
- **Disk alerts:** alert before the `data` disk hits ~75% — GC needs free space.
- **Healthchecks:** `docker compose ps` shows health; external check: `https://<fqdn>:5043/v2/` (expects 401 = alive).
- **Cert expiry:** the internal cert lasts 10y; track it. Re-run `gen-internal-cert.sh` + `docker compose restart nginx` to rotate.
- **Updates:** watch for new `nginx` / `registry` / `joxit` releases; re-pin digests deliberately, then `docker compose pull && docker compose up -d`. Test in a staging copy first.
- **Backups verified:** a backup you haven't restored is a guess.

## 8. Day-2 commands
```bash
docker compose ps                     # status + health
docker compose logs -f --tail=100     # tail logs
docker compose restart nginx          # after cert/htpasswd/nginx.conf changes
docker compose pull && docker compose up -d   # apply new pinned images
curl -k -u yeedu https://registry.yeedu.local:5043/v2/_catalog   # list repos
```
