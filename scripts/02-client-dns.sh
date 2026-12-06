#!/usr/bin/env bash
# Run on every OTHER VM: use Pi-hole as DNS
# Usage: bash scripts/02-client-dns.sh <pihole-ip>   |   bash scripts/02-client-dns.sh --remove
set -euo pipefail
CONF=/etc/systemd/resolved.conf.d/pihole.conf

if [ "${1:-}" = "--remove" ]; then
  sudo rm -f "$CONF"
  sudo systemctl restart systemd-resolved
  echo "Pi-hole DNS config removed."
  exit 0
fi

cd "$(dirname "$0")/.."
if [ -f .env ]; then set -a; . ./.env; set +a; fi
IP="${1:-${PIHOLE_IP:-}}"
FALLBACK_DNS="${FALLBACK_DNS:-1.1.1.1}"
[ -n "$IP" ] || { echo "Usage: $0 <pihole-ip>"; exit 1; }

sudo mkdir -p /etc/systemd/resolved.conf.d
sudo tee "$CONF" >/dev/null <<CONFIG
[Resolve]
DNS=${IP} ${FALLBACK_DNS}
Domains=~.
CONFIG
sudo systemctl restart systemd-resolved
resolvectl status | grep -E "DNS Servers|Current DNS" || true
echo "Done. This VM now uses Pi-hole at ${IP}."
