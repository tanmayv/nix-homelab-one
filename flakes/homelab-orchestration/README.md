# homelab-orchestration

Host-local orchestration pieces for managed NixOS appliances.

## Scope

This flake owns deployment lifecycle tooling such as:
- `homelab-deployd`
- `homelab-healthcheck`
- `homelab-rollback-helper`
- the `homelab.deployd` NixOS module

It is intentionally separate from `flakes/homelab-services`, which owns routing and service modules.

## Current status

Initial MVP scaffolding is implemented:
- local deploy/status/confirm/rollback commands
- local health-check helper
- timeout-based rollback helper
- NixOS module that installs tools and writes `/etc/homelab-deployd/config.json`

This is not yet a full remote control plane daemon/API.
