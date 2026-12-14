#!/usr/bin/env bash
# Optional: create a self-signed certificate and load it into APISIX (HTTPS on 9443).
# For a public server, use a real certificate (e.g. Let's Encrypt) instead.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"
# shellcheck source=/dev/null
source "$REPO_DIR/.env"

DOMAIN="${1:-api.local}"
CERT_DIR="$REPO_DIR/certs"
mkdir -p "$CERT_DIR"

openssl req -x509 -newkey rsa:2048 -nodes -days 365 \
  -keyout "$CERT_DIR/$DOMAIN.key" -out "$CERT_DIR/$DOMAIN.crt" \
  -subj "/CN=$DOMAIN" -addext "subjectAltName=DNS:$DOMAIN" 2>/dev/null

if ! command -v jq >/dev/null 2>&1; then
  sudo apt-get install -y jq
fi

jq -n --arg cert "$(cat "$CERT_DIR/$DOMAIN.crt")" \
      --arg key "$(cat "$CERT_DIR/$DOMAIN.key")" \
      --arg sni "$DOMAIN" \
      '{cert: $cert, key: $key, snis: [$sni]}' |
  curl -fsS -o /dev/null -X PUT "http://127.0.0.1:9180/apisix/admin/ssls/demo" \
    -H "X-API-KEY: $ADMIN_KEY" -H "Content-Type: application/json" -d @-

echo "Certificate for $DOMAIN loaded. Test with:"
echo "  curl --cacert certs/$DOMAIN.crt --resolve $DOMAIN:9443:127.0.0.1 https://$DOMAIN:9443/health"
