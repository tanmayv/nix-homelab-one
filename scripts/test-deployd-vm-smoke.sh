#!/usr/bin/env bash
set -euo pipefail

base_url="${1:-http://127.0.0.1:8080}"

echo "[smoke] checking demo HTTP endpoint at $base_url"
curl -fsS "$base_url/" | grep -F 'deployd vm ok' >/dev/null

echo "[smoke] HTTP endpoint looks good"
echo "[smoke] next manual checks inside the VM:"
echo "  ssh -p 2222 root@127.0.0.1"
echo "  homelab-deployd request --action status"
echo "  homelab-deployd request --action healthcheck --params '{\"healthProfiles\":[\"base\",\"ingress\"]}'"
