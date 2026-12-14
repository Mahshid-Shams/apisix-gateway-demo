#!/usr/bin/env bash
# Full setup on a fresh Debian VM, in order.
set -euo pipefail

cd "$(dirname "$0")/.."

./scripts/install-docker.sh
./scripts/install-etcd.sh
./scripts/prepare-apisix.sh
sudo docker compose up -d --build
./scripts/setup-routes.sh
./scripts/test-auth.sh
