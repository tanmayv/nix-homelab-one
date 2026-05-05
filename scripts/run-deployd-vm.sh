#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo_root"

echo "[1/2] building deployd VM"
nix build .#nixosConfigurations.deployd-vm.config.system.build.vm

echo "[2/2] starting deployd VM"
exec ./result/bin/run-deployd-vm-vm
