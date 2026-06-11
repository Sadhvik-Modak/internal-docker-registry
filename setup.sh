#!/usr/bin/env bash
# Regenerate auth credentials + self-signed TLS cert for the registry.
# Username is fixed to "yeedu"; password is randomly generated.
set -euo pipefail
cd "$(dirname "$0")"

USER="yeedu"
DOMAIN="${REGISTRY_DOMAIN:-myregistrydomain.com}"
mkdir -p auth data

# 1) random password
PASS="$(openssl rand -base64 18 | tr -d '/+=' | cut -c1-24)"
printf '%s\n' "$PASS" > auth/registry-password.txt
chmod 600 auth/registry-password.txt

# 2) bcrypt htpasswd (nginx:alpine supports bcrypt)
docker run --rm --entrypoint htpasswd httpd:2 -Bbn "$USER" "$PASS" > auth/nginx.htpasswd

# 3) self-signed TLS cert (10y), valid for the domain + localhost
openssl req -newkey rsa:4096 -nodes -sha256 \
  -keyout auth/domain.key -x509 -days 3650 -out auth/domain.crt \
  -subj "/CN=${DOMAIN}" \
  -addext "subjectAltName=DNS:${DOMAIN},DNS:localhost,IP:127.0.0.1"
chmod 600 auth/domain.key

# 4) registry HTTP secret if missing
[ -f .env ] || printf 'REGISTRY_HTTP_SECRET=%s\n' "$(openssl rand -hex 32)" > .env

echo
echo "Credentials generated:"
echo "  username: ${USER}"
echo "  password: ${PASS}   (also saved in auth/registry-password.txt)"
echo "Run: docker compose up -d"
