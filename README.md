# Yeedu Docker Registry (nginx + basic-auth + web UI)

Self-hosted Docker registry behind an nginx reverse proxy with HTTP basic
authentication and TLS, plus a web UI, following the official
[distribution nginx recipe](https://distribution.github.io/distribution/recipes/nginx/).

## Credentials

| | |
|---|---|
| **Username** | `yeedu` |
| **Password** | randomly generated — see `auth/registry-password.txt` |
| **Endpoint** | `https://myregistrydomain.com:5043` (push/pull) |
| **Web UI**   | `https://myregistrydomain.com:5043/` (same URL, in a browser) |

The UI ([joxit/docker-registry-ui](https://github.com/Joxit/docker-registry-ui))
and the registry API share one origin, so a single basic-auth login covers both.

## Architecture

```
browser / docker CLI
        │  https://…:5043  (TLS + basic-auth)
        ▼
   nginx (edge)        auth/nginx.conf — TLS, basic-auth, "/" + "/v2/"
        ▼
   ui (joxit)          serves the web UI, proxies "/v2/" → registry
        ▼
   registry:3          internal only, blob storage in ./data
```

## Layout

```
docker-compose.yml      nginx (5043:443) + ui (joxit) + registry:3
.env                    REGISTRY_HTTP_SECRET (gitignored)
setup.sh                regenerate password / htpasswd / TLS cert
gc.sh                   garbage-collect deleted image blobs
backup.sh               consistent backup of data + config
gen-internal-cert.sh    internal CA + cert for on-prem TLS
registry.service        optional systemd unit
PRODUCTION.md           production runbook
auth/
  nginx.conf            edge proxy: TLS + basic_auth for UI and API
  nginx.htpasswd        bcrypt user:hash for "yeedu"
  registry-password.txt the plaintext random password
  domain.crt/.key       self-signed TLS cert (CN=myregistrydomain.com)
data/                   registry blob storage (persisted)
```

## Run

```bash
docker compose up -d
docker compose ps          # all three should be (healthy)
```

## Use it

The registry uses a **self-signed cert** and the hostname `myregistrydomain.com`.
On the client machine:

```bash
# 1. resolve the hostname to where the stack runs (e.g. localhost)
echo "127.0.0.1 myregistrydomain.com" | sudo tee -a /etc/hosts

# 2. trust the self-signed cert for this registry
sudo mkdir -p /etc/docker/certs.d/myregistrydomain.com:5043
sudo cp auth/domain.crt /etc/docker/certs.d/myregistrydomain.com:5043/ca.crt

# 3. log in (password is in auth/registry-password.txt)
docker login myregistrydomain.com:5043 -u yeedu

# 4. push
docker tag alpine myregistrydomain.com:5043/alpine
docker push myregistrydomain.com:5043/alpine
```

### Web UI

Open `https://myregistrydomain.com:5043/` in a browser, accept the self-signed
cert warning, and log in with `yeedu` / the password above. You can browse
repositories, tags, image digests, and delete images (delete is enabled).

## Rotate the password

```bash
./setup.sh                  # new random password + htpasswd (+ fresh cert)
docker compose restart nginx
```

## Production

For a real deployment (real cert, dedicated disk, GC + backups, hardening):
**see [PRODUCTION.md](PRODUCTION.md)**.
