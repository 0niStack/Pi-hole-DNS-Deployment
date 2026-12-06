#!/usr/bin/env bash
# Run on the Pi-hole VM: allow DNS + web UI only from your network (UFW)
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -f .env ]; then set -a; . ./.env; set +a; fi
CIDR="${1:-${ALLOW_CIDR:-}}"
[ -n "$CIDR" ] || { echo "Usage: $0 <cidr>  e.g. 10.0.0.0/24"; exit 1; }
command -v ufw >/dev/null || { echo "ufw not installed. Use your cloud security group instead."; exit 1; }

sudo ufw allow from "$CIDR" to any port 53
sudo ufw allow from "$CIDR" to any port "${WEB_PORT:-80}" proto tcp
sudo ufw status
echo "NOTE: Docker publishes ports through iptables and can bypass UFW. Restrict with your cloud security group too."
