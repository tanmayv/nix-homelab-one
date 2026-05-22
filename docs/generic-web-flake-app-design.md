# Generic web flake app design

## Status

First-slice design for a future `generic-web-flake-app` extension lane. This slice is schema/metadata/test focused only: no Dawnstar enablement, no real deploy, no public exposure, no container implementation, and no DB provisioning implementation.

## Goal

Allow an operator/dev MCP workflow to propose a bounded web app from an approved, pinned flake source. The production lane must use built Nix closures only, never runtime `git clone`, `npm install`, shell scripts, or arbitrary local flake paths.

A Wellness-like app should be representable as:

- static frontend selected from a flake package attr
- server selected from a flake package/app attr
- server listens on a declared localhost port
- frontend is served as static files
- `/api` or another declared path can route to the server
- publish metadata describes host/access/websockets/path intent
- secrets are logical refs only and become systemd credentials/env metadata
- DB is requested as a typed capability, not as a caller-provided plaintext DSN

## Source model

Production instances reference only approved source metadata:

- `sourceId`
- pinned `revision`
- `narHash` or lock/provenance metadata
- selected attr paths such as `packages.x86_64-linux.default` or `apps.x86_64-linux.server`

No arbitrary local path is accepted in this lane. A trusted local path lane may be added later, but must be auth/scoped, allowlisted, audited, and separate from generic extension requests.

## Runtime model

The server command is argv-only:

- package mode: built package binary plus argv
- app mode: built flake app program plus argv
- no shell strings
- no `sh -c`
- no metachar command interpretation

The service uses the built Nix closure. Runtime source checkout/build/install steps are out of scope and should be rejected.

## Publish/firewall model

Publish intent is constrained metadata:

- host
- access: default `lan`; `lan+vpn` allowed; `public` deferred/gated by explicit approval
- optional path
- optional websockets

Firewall is access intent only. The extension cannot request raw iptables/nftables rules or raw port openings. Core lowering decides reverse proxy/firewall behavior.

## DB model

DB is a typed capability request:

- `postgres`: request database/role metadata; platform generates DSN/credentials and injects them via systemd credentials/env metadata
- `sqlite`: path must be relative to a declared state dir/item, never an arbitrary host path

The caller never supplies plaintext DSNs or credential values.

## Secret model

Secrets are logical refs only. Callers bind logical names to secret request IDs. Services receive them via credentials/env metadata. Callers cannot set runtime secret paths and cannot provide plaintext values.

## First implementation slice

- Add settings schema for `generic-web-flake-app`
- Add schema lane enum
- Add fixtures/checks for valid and invalid settings
- Add a lowering/eval proof using an already-built tiny closure argv to prove current lowering can wire:
  - no shell in `ExecStart`
  - logical secret `LoadCredential`
  - `StateDirectory`
  - health metadata
  - LAN publish metadata

## Deferred

- NixOS container/systemd-nspawn isolation lowering
- DB provisioning implementation
- `/api` static/frontend reverse-proxy split implementation
- public exposure
- Dawnstar enablement or deploy
