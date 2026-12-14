#!/usr/bin/env bash
# Install etcd natively on the VM as a systemd service, running as its own user.
set -euo pipefail

ETCD_VER="${ETCD_VER:-v3.5.31}"
ARCH="$(dpkg --print-architecture)"   # amd64 or arm64
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"

if ! command -v etcd >/dev/null 2>&1; then
  echo "Downloading etcd ${ETCD_VER} (${ARCH})..."
  TMP="$(mktemp -d)"
  curl -fsSL "https://github.com/etcd-io/etcd/releases/download/${ETCD_VER}/etcd-${ETCD_VER}-linux-${ARCH}.tar.gz" \
    -o "$TMP/etcd.tar.gz"
  tar -xzf "$TMP/etcd.tar.gz" -C "$TMP" --strip-components=1
  sudo install -m 0755 "$TMP/etcd" "$TMP/etcdctl" "$TMP/etcdutl" /usr/local/bin/
  rm -rf "$TMP"
fi

# Dedicated system user: etcd does not need root
if ! id etcd >/dev/null 2>&1; then
  sudo useradd --system --home-dir /var/lib/etcd --shell /usr/sbin/nologin etcd
fi
sudo mkdir -p /var/lib/etcd
sudo chown etcd:etcd /var/lib/etcd
sudo chmod 700 /var/lib/etcd

sudo cp "$REPO_DIR/etcd/etcd.service" /etc/systemd/system/etcd.service
sudo systemctl daemon-reload
sudo systemctl enable --now etcd

sleep 2
etcdctl --endpoints=http://127.0.0.1:2379 endpoint health
