#!/usr/bin/env bash
# Generate an internal CA + server cert for the registry's TLS (on-prem, no Let's Encrypt).
# Writes auth/domain.crt + auth/domain.key (what nginx.conf already points at) and
# auth/ca.crt (distribute to every docker client). Run once on the registry host.
#
# If you have a corporate/internal CA, skip this and drop its cert at auth/domain.{crt,key}.
set -euo pipefail
cd "$(dirname "$0")"

HOSTNAME="${1:?usage: ./gen-internal-cert.sh <fqdn> [ip]}"
IP="${2:-}"
DAYS=3650
cd auth

# 1. internal CA (keep ca.key secured/offline)
if [ ! -f ca.key ]; then
  openssl genrsa -out ca.key 4096
  openssl req -x509 -new -nodes -sha512 -days "$DAYS" -key ca.key -out ca.crt \
    -subj "/C=US/O=Yeedu/CN=Yeedu Internal Registry CA"
fi

# 2. server key + CSR
openssl genrsa -out domain.key 4096
openssl req -new -sha512 -key domain.key -out domain.csr \
  -subj "/C=US/O=Yeedu/CN=${HOSTNAME}"

# 3. SAN (required by docker/modern TLS)
san="DNS:${HOSTNAME},DNS:localhost,IP:127.0.0.1"
[ -n "$IP" ] && san="${san},IP:${IP}"
cat > v3.ext <<EOF
authorityKeyIdentifier=keyid,issuer
basicConstraints=CA:FALSE
keyUsage=digitalSignature,nonRepudiation,keyEncipherment,dataEncipherment
extendedKeyUsage=serverAuth
subjectAltName=${san}
EOF

# 4. sign
openssl x509 -req -sha512 -days "$DAYS" \
  -extfile v3.ext -CA ca.crt -CAkey ca.key -CAcreateserial \
  -in domain.csr -out domain.crt

chmod 600 *.key
rm -f domain.csr v3.ext
echo
echo "Wrote auth/domain.crt, auth/domain.key (CN=${HOSTNAME}, SAN=${san})"
echo "Distribute auth/ca.crt to clients:"
echo "  sudo mkdir -p /etc/docker/certs.d/${HOSTNAME}:5043"
echo "  sudo cp auth/ca.crt /etc/docker/certs.d/${HOSTNAME}:5043/ca.crt"
echo "Then: docker compose restart nginx"
