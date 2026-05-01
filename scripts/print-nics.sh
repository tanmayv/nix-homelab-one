#!/usr/bin/env bash
set -euo pipefail

echo "== ip -br link =="
ip -br link || true
echo

echo "== MAC addresses (/sys/class/net/*/address) =="
for nic in /sys/class/net/*; do
  name="$(basename "$nic")"
  mac="$(cat "$nic/address" 2>/dev/null || echo "unknown")"
  echo "$name $mac"
done | sort
echo

echo "== udev properties (ID_NET_NAME_*) =="
for name in $(ls /sys/class/net | sort); do
  echo "-- $name --"
  udevadm info -q property -p "/sys/class/net/$name" 2>/dev/null | \
    grep -E '^(ID_NET_NAME|ID_NET_DRIVER|ID_MODEL|ID_PATH)=|^INTERFACE=' || true
done

