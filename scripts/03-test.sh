#!/usr/bin/env bash
# Usage: bash scripts/03-test.sh [pihole-ip]   (default 127.0.0.1)
set -uo pipefail
cd "$(dirname "$0")/.."
if [ -f .env ]; then set -a; . ./.env; set +a; fi
S="${1:-127.0.0.1}"
command -v dig >/dev/null || sudo apt-get install -y dnsutils

echo "== Normal domain via $S =="
dig +short +time=3 +tries=1 @"$S" google.com

echo "== Ad domain via $S (expect 0.0.0.0) =="
R=$(dig +short +time=3 +tries=1 @"$S" doubleclick.net | head -1)
echo "$R"
if [ "$R" = "0.0.0.0" ]; then echo "PASS: blocked"; else echo "WARN: not blocked (gravity may still be updating)"; fi
