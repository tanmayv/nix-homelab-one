#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo_root"

echo "[1/2] building deployd VM GUI"
nix build .#nixosConfigurations.deployd-vm-gui.config.system.build.vm

echo "[2/2] starting deployd VM GUI"
vm_runner=""
for candidate in ./result/bin/run-*-vm; do
  if [ -e "$candidate" ]; then
    vm_runner="$candidate"
    break
  fi
done
if [ -z "$vm_runner" ]; then
  echo "Could not find VM runner under ./result/bin" >&2
  exit 1
fi
exec "$vm_runner"
