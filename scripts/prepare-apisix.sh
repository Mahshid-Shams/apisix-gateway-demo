#!/usr/bin/env bash
# Generate secrets (.env) and install the APISIX config with the right owner.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"
ENV_FILE="$REPO_DIR/.env"

# The apisix user inside the official image
APISIX_UID=636
APISIX_GID=636

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Generating new keys in .env"
  umask 077
  cat >"$ENV_FILE" <<EOF
ADMIN_KEY=$(openssl rand -hex 16)
API_KEY=$(openssl rand -hex 24)
DOCS_USER=docs
DOCS_PASSWORD=$(openssl rand -base64 18 | tr -d '=+/')
EOF
fi

# shellcheck source=/dev/null
source "$ENV_FILE"

sudo mkdir -p /opt/apisix/conf
sed "s/__ADMIN_KEY__/${ADMIN_KEY}/" "$REPO_DIR/apisix/config.yaml.template" |
  sudo tee /opt/apisix/conf/config.yaml >/dev/null

# APISIX runs as UID 636 and must be able to write its config at startup
sudo chown "${APISIX_UID}:${APISIX_GID}" /opt/apisix/conf/config.yaml
sudo chmod 660 /opt/apisix/conf/config.yaml

echo "APISIX config installed at /opt/apisix/conf/config.yaml"
