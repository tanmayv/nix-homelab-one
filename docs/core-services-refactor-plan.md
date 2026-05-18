# Core services refactor plan

Status: mapping approved, alias compatibility implemented, and bulk read-side rewrite implemented.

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

## Remaining intentional legacy paths

These are the main paths intentionally left legacy after the compatibility + read-side rewrite slices.

### Legacy option owners still in place

| File | Legacy owner path(s) kept for now | Why still legacy |
| --- | --- | --- |
| `flakes/homelab-services/modules/homelab/home-assistant/default.nix` | `options.homelab.home-assistant` | Canonical path is provided by alias; moving declarations is a separate higher-risk slice. |
| `flakes/homelab-services/modules/homelab/mqtt/default.nix` | `options.homelab.mqtt` | Same: compatibility is proven, but owner move is not needed yet. |
| `flakes/homelab-services/modules/homelab/lan-dashboard/default.nix` | `options.homelab.lan-dashboard` | Same; keep owner stable while publish/router interactions still lower to legacy owners. |
| `flakes/homelab-services/modules/homelab/databases/default.nix` | `options.homelab.databases.postgresql` | Whole subtree is canonically `homelab.core.data.databases`, but legacy owner remains for compatibility. |
| `flakes/homelab-services/modules/homelab/nas/default.nix` | `options.homelab.nas` | Host-local storage module; owner move is not needed for current migration work. |
| `flakes/homelab-services/modules/homelab/gpg-agent/default.nix` | `options.homelab.gpgAgent` | Operator/security tool; safe to leave as legacy owner during transition. |
| `flakes/homelab-services/modules/homelab/neovim/default.nix` | `options.homelab.neovim` | Operator tool; low value in moving declarations immediately. |
| `flakes/homelab-services/modules/homelab/hello-world/default.nix` | `options.homelab.helloWorld` | Fixture module; alias is enough for now. |

### Legacy set-side assignments intentionally retained

| File | Legacy set-side path(s) kept for now | Why still legacy |
| --- | --- | --- |
| `homelab/ai-managed-module.nix` | `homelab.home-assistant.*`, `homelab.mqtt.*`, `homelab.lan-dashboard.*`, `homelab.helloWorld.*` | Existing host-facing service enable/publish assignments are clearer and lower risk left as legacy during alias compatibility. |
| `hosts/dawnstar/default.nix` | `homelab.gpgAgent.*`, `homelab.neovim.*`, `homelab.nas.*`, `homelab.databases.postgresql.*` | Host-local enablement/config assignments stay legacy to avoid unnecessary churn and alias-recursion risk. |
| service modules themselves | writes to `homelab.services`, `homelab.backups`, `homelab.router.dns`, `homelab.firewall` | These are existing legacy owners/lowerers; changing write-side ownership is a different refactor than read-side canonicalization. |

## Criteria for any future declaration move

Only move legacy option owners to canonical `homelab.core.*` declarations when all of the following are true:
- the alias compatibility layer has been proven in builds/tests already
- the declaration move can be done without recursive alias/self-reference traps
- affected host configs can either stay readable or be migrated in a dedicated follow-up slice
- Dawnstar/VPS builds and relevant publish/secrets/firewall checks still pass
- there is clear product value beyond cosmetic namespace cleanup

Until then, canonical read-side references plus compatibility aliases are sufficient.

## Recommended next step

This inventory is enough to unblock returning to service migration planning when desired.
If another namespace slice is needed later, prefer a small owner-move proposal per module family instead of a broad sweep.
