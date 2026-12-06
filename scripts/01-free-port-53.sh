#!/usr/bin/env bash
# Run on the Pi-hole VM: stop systemd-resolved from binding port 53
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -f .env ]; then set -a; . ./.env; set +a; fi
FALLBACK_DNS="${FALLBACK_DNS:-1.1.1.1}"

sudo mkdir -p /etc/systemd/resolved.conf.d
sudo tee /etc/systemd/resolved.conf.d/pihole.conf >/dev/null <<CONF
[Resolve]
DNSStubListener=no
DNS=127.0.0.1 ${FALLBACK_DNS}
CONF
sudo ln -sf /run/systemd/resolve/resolv.conf /etc/resolv.conf
sudo systemctl restart systemd-resolved
echo "Port 53 freed. This VM now resolves via 127.0.0.1 (Pi-hole), falling back to ${FALLBACK_DNS}."
