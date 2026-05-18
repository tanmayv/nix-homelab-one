# Core services refactor plan

Status: mapping proposal for the next protected-core namespace slice.

## Goal

Finish the protected core-service namespace layer before resuming extension/app migration work.

This slice is about services and tools that are:
- owned by reviewed core config
- not extension-managed
- shared platform dependencies or operator-facing core tooling
- potential capability providers for extensions later

This slice is **not** for Music Assistant/MiniDLNA extension migration, and it should not remove legacy option owners yet.

## What counts as a core service here

A module belongs under `homelab.core.*` when it is one or more of:
- a protected platform dependency used by multiple apps/services
- a host-wide service whose lifecycle should stay core-owned
- a storage/data/security/operator capability exposed to the platform
- a reviewed fixture or test utility that is intentionally part of the core platform graph

A module should **not** move into `homelab.extension.*` just because it publishes an HTTP endpoint. `homelab.extension.*` is the request surface for app/extensions, not the place where core platform services live.

## Proposed canonical mapping

| Current path | Proposed canonical path | Classification | Rationale |
| --- | --- | --- | --- |
| `homelab.home-assistant` | `homelab.core.services.homeAssistant` | core service | Protected home-automation base service; apps/extensions may integrate with it later but should not own it. |
| `homelab.mqtt` | `homelab.core.services.mqtt` | core service | Shared broker capability used by devices and Home Assistant. |
| `homelab.lan-dashboard` | `homelab.core.services.lanDashboard` | core service | Core LAN observability/admin surface built from router/firewall state. |
| `homelab.databases` | `homelab.core.data.databases` | core data service subtree | Shared database/data capability subtree for core and future extensions. |
| `homelab.nas` | `homelab.core.storage.nas` | core storage service | Protected NAS mount topology/capability provider. |
| `homelab.gpgAgent` | `homelab.core.security.gpgAgent` | core security/operator service | Host security + operator credential tooling, not extension-owned. |
| `homelab.neovim` | `homelab.core.operatorTools.neovim` | core operator tool | Operator-facing tool, not a runtime platform dependency, but still core-owned if we rename it. |
| `homelab.helloWorld` | `homelab.core.fixtures.helloWorld` | core fixture | Explicit ingress/test fixture rather than an app extension. |

## Why these buckets

### `homelab.core.services.*`
Use this for protected long-running platform services that apps may depend on:
- Home Assistant
- MQTT
- LAN dashboard

These are all service-like, host-visible, and operationally meaningful platform components.

### `homelab.core.data.*`
Use this for shared persistence substrates:
- the full `databases` subtree today (starting with PostgreSQL)
- future shared DB/cache primitives could also live here without another top-level rename

### `homelab.core.storage.*`
Use this for storage topology/capability providers:
- NAS mounts

### `homelab.core.security.*`
Use this for security/credential infrastructure that is host/operator owned:
- gpg-agent / pcscd / YubiKey support

### `homelab.core.operatorTools.*`
Use this for operator tooling that is core-owned but not really a platform dependency:
- Neovim

This keeps it out of `services.*` while still making the ownership explicit.

### `homelab.core.fixtures.*`
Use this for intentionally core-owned test/demo fixtures:
- helloWorld

This avoids implying that the hello-world service is a real business/service dependency.

## What remains legacy for now

Even after the next compatibility slice, these will intentionally remain legacy in the first phase:
- legacy option owner declarations in module files
- root `enable` toggles where setting through aliases risks recursion
- many set-side assignments in host configs, until alias behavior is proven for each module family

The first code slice should only add canonical aliases and read/set-through-new-path eval proofs.

## Compatibility plan

### Phase 1: aliases only
Add canonical aliases pointing at legacy owners:
- `homelab.core.services.homeAssistant` -> `homelab.home-assistant`
- `homelab.core.services.mqtt` -> `homelab.mqtt`
- `homelab.core.services.lanDashboard` -> `homelab.lan-dashboard`
- `homelab.core.data.databases` -> `homelab.databases`
- `homelab.core.storage.nas` -> `homelab.nas`
- `homelab.core.security.gpgAgent` -> `homelab.gpgAgent`
- `homelab.core.operatorTools.neovim` -> `homelab.neovim`
- `homelab.core.fixtures.helloWorld` -> `homelab.helloWorld`

Rules:
- keep legacy option declarations in place
- no intended runtime behavior change
- no bulk internal rewrite yet

### Phase 2: eval proofs
Add a dedicated check similar to `namespace-compat-eval` covering at least:
- Home Assistant enable/publish alias behavior
- MQTT enable/port/bind alias behavior
- LAN dashboard publish/bind alias behavior
- PostgreSQL enable/database/role alias behavior
- NAS share alias behavior
- GPG agent enable/user alias behavior
- Neovim enable/default editor alias behavior, if included
- helloWorld enable/publish alias behavior

### Phase 3: bulk internal rewrite
Only after the alias layer is proven:
- update internal consumers to canonical `homelab.core.*` paths
- keep legacy compatibility aliases in place
- avoid moving/removing option owners yet

## Expected checks for the alias slice

Minimum:
- `nix build .#checks.x86_64-linux.namespace-compat-eval --no-link`
- new core-services namespace eval check
- `nix build .#nixosConfigurations.dawnstar.config.system.build.toplevel --no-link`
- `nix build .#nixosConfigurations.vps.config.system.build.toplevel --no-link` when touched paths affect shared/edge config

Likely additional targeted checks:
- Home Assistant publish behavior
- MQTT/firewall interplay
- service-registry/publish derivations if LAN dashboard or helloWorld aliases affect them

## Relationship to `homelab.extension.*`

These modules remain protected core ownership.

Extensions may later request capabilities that depend on them, for example:
- Home Assistant API/provider access
- MQTT broker access
- PostgreSQL database access
- NAS media roots

But those requests should be expressed through `homelab.extension.*` request surfaces and lowered by core policy. Extensions should not directly configure these core modules.

## Recommended next code slice

1. Add a small compatibility module for the mappings above.
2. Add a focused eval check for core-service alias read/write equivalence.
3. Build Dawnstar/VPS as needed.
4. After review, do a separate bulk internal rewrite for these modules.
