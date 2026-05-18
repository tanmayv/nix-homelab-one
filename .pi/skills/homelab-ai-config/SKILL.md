---
name: homelab-ai-config
description: Safely work on nix-homelab-one configuration, extension metadata, canary migrations, secret request metadata, and reviewed core changes while preserving deployd/VM-first safety boundaries.
allowed-tools: read edit write bash
---

# Homelab AI Config

Use this skill when working in the `nix-homelab-one` / `nix-homelab-config` repository.

The repo is evolving from legacy AI-managed NixOS config toward:

- protected core platform config
- extension/app metadata and canaries
- trusted action tools
- deployd-managed rollouts
- VM/test-first validation

Current deployed repo path on Dawnstar:

```text
/home/tanmay/nix-homelab-one
```

Do not assume `/home/tanmay/nix-homelab-config` exists on Dawnstar.

## Start here

Before making non-trivial changes, read:

- `AGENTS.md`
- `docs/README.md`
- `docs/v1-architecture.md`
- `docs/service-migration-plan.md`
- `docs/dawnstar-canary-deploy-checklist.md`
- relevant tests under `tests/`

Prefer current docs over deprecated/historical docs.

## Safety rules

1. **No plaintext secrets**
   - Never commit, print, log, paste, or request plaintext tokens/passwords.
   - Secret flow is metadata-only request + trusted/write-only fulfillment.
   - Services should consume secrets via `/run/secrets/...` or systemd credentials.

2. **No direct production deploys**
   - Do not deploy, restart, switch, or mutate Dawnstar/VPS unless the user explicitly asks.
   - Managed deploys must go through `homelab-deployd`, not plain `nixos-rebuild switch`.

3. **VM/test first**
   - Use small vertical slices.
   - Add eval/NixOS tests where practical.
   - Use `~/projects/nix/test-vm` for deploy-like activation when runtime behavior changes.

4. **One real canary at a time**
   - Host canary enablement lives in `hosts/dawnstar/migrations/extensions-canary.nix`.
   - Do not enable multiple new canaries without explicit approval.

5. **Clean up old code after cutover**
   - Keep old hand-written production config during canary.
   - After canary + production cutover are proven and explicitly approved, remove/disable old hand-written service/publication/backup/helper definitions promptly.

## Namespace direction

Use these conceptual namespaces for new design/refactors:

- `homelab.core.*` — protected platform-owned options and policy/lowering.
- `homelab.extension.*` — extension-accessible request surfaces.

Core-owned examples:

- router/firewall/VPN/netns
- DNS/ingress/Cloudflare/cloudflared
- deployd/control-plane
- secret materialization
- backup framework
- Home Assistant base
- NAS mounts

Extension-accessible examples:

- app publish requests
- requested access class (`lan`, `lan+vpn`, `public`)
- health/backup metadata
- logical secret refs
- capability requests such as NAS media root, media group, Home Assistant API, MQTT, DB

Extensions must not directly mutate router/firewall/proxy/secrets internals. Core policy lowers approved extension requests.

Existing code still uses legacy paths such as `homelab.router`, `homelab.firewall`, `homelab.services`, `homelab.aiSecrets`, and `homelab.extensionsPrototype`. Preserve compatibility until a reviewed namespace migration updates them.

## Preferred lanes

### Core/protected

Use for platform-critical or privileged components:

- router/firewall/VPN/netns
- deployd/control-plane
- secrets/SOPS materialization
- backup framework
- Home Assistant base
- NAS mounts
- PostgreSQL engine/provisioning initially

Core changes are allowed only when explicitly requested or clearly required. Keep them small, explain risk/rollback, and build affected hosts.

### Extension/generic app

Use for bounded app services with:

- process/runtime command
- ports
- state dirs
- health checks
- publish metadata
- backups
- logical secret refs

Add authoritative metadata under:

```text
extensions/sources.json
extensions/instances/*.json
extensions/packs/*/metadata.json
extensions/ir/*.json
```

Add proof checks under `tests/` and wire them in `flake.nix`.

### Trusted action

Use for AI-invoked operations that need service tokens internally.

Rules:

- AI supplies typed input only.
- Runner resolves secrets internally.
- No token/path override from caller.
- Output is sanitized and schema-bounded.
- Confirmation/audit policy belongs in control-plane integration.

## Adding or migrating an app

1. Decide lane: core, extension, or trusted action.
2. If migrating an existing service, inventory old unit(s), ports, state, secrets, backups, DNS/proxy, firewall, netns, and dependencies.
3. Add metadata/proof first; do not change production runtime yet.
4. Add a canary with unique instance id, port, hostname, and state.
5. VM/test before real host enablement.
6. Enable on Dawnstar only after explicit approval.
7. After proven cutover, remove old hand-written config with explicit cleanup notes.

For a new extension canary, add/update:

```text
extensions/sources.json
extensions/instances/<name>.json
extensions/packs/<pack>/metadata.json
extensions/ir/<name>.json
tests/extensions-prototype-authoritative-<name>.nix
```

Assert generated:

- systemd unit name
- `ConditionPathExists` for pending secrets
- `LoadCredential` for runtime secrets
- secret request restart/reload units
- publish metadata
- lowered health metadata
- backup metadata
- safe `ExecStart`/environment with no inline secrets

## Publishing endpoints

Current legacy publication source is `homelab.services`:

```nix
homelab.services.apps."app.mundus.in" = {
  access = "lan"; # lan | lan+vpn | public
  upstream = "http://127.0.0.1:PORT";
  websockets = false;
};
```

Use extension publish metadata for new canaries where possible. Public exposure requires explicit operator approval and both Dawnstar/VPS builds.

## Firewall requests

Avoid raw firewall openings for app HTTP services; prefer reverse proxy/service registry paths.

If a raw port is unavoidable, document why and keep it narrow. For untrusted/canary services that bind `0.0.0.0`, add guard assertions preventing accidental raw exposure.

Current legacy AI request bridge is `homelab.aiFirewall.*`; future direction is an extension request surface under `homelab.extension.*` lowered by core firewall policy.

## Secret requests

Legacy metadata file:

```text
homelab/ai-secrets.nix
```

Example:

```nix
requests.my-app-api-key = {
  app = "my-app";
  key = "api_key";
  owner = "my-app";
  group = "my-app";
  mode = "0400";
  path = "/run/secrets/my-app-api-key";
  restartUnits = [ "my-app.service" ];
};
```

Extension metadata should use logical secret names and systemd credentials:

```json
"logicalSecrets": {
  "api-token": "my-app-api-key"
}
```

```json
"secretRefs": [
  { "logicalName": "api-token", "secretId": "my-app-api-key" }
]
```

Runtime code should read:

```text
$CREDENTIALS_DIRECTORY/api-token
```

Never add plaintext values.

## Core networking/web UI direction

After Music Assistant/MiniDLNA migration, networking should be refactored around:

- `homelab.core.network.*` for protected router/firewall/DNS/ingress/VPN/netns config
- `homelab.extension.*` for app/extension requests
- constrained `homelab.userManaged.*` overlays written by the web UI

The web UI may change validated operator-owned values such as domain, ACME email, Cloudflare zone, DNS target address, and secret request metadata. It must not write secret values or arbitrary Nix.

See:

```text
docs/core-networking-refactor-design.md
```

## Validation

Run focused checks for your change. Common commands:

```bash
nix build .#checks.x86_64-linux.extension-schema-fixtures --no-link
nix build .#nixosConfigurations.dawnstar.config.system.build.toplevel --no-link
nix build .#nixosConfigurations.vps.config.system.build.toplevel --no-link
```

For extension canaries, also run the relevant authoritative/lowering/runtime checks, for example:

```bash
nix build .#checks.x86_64-linux.extension-authoritative-nfc-music-proxy-canary --no-link
nix build .#checks.x86_64-linux.extensions-prototype-authoritative-nfc-music-proxy-canary --no-link
```

Use `nix flake check` only when practical; it may be broader/slower than needed.

## Dawnstar deploy flow

Only when explicitly approved:

```bash
cd /home/tanmay/nix-homelab-one
homelab-deployd request --action deploy --params '{"flake":"/home/tanmay/nix-homelab-one","host":"dawnstar"}'
homelab-deployd request --action status
```

Verify candidate health, then confirm:

```bash
homelab-deployd request --action confirm --params '{"deploymentId":"<id>"}'
```

Rollback if needed:

```bash
homelab-deployd request --action rollback --params '{"deploymentId":"<id>"}'
```

## Summary checklist

In your final response include:

- files changed
- checks run
- runtime/deploy impact
- secret requests added/changed, if any
- canary/cutover status
- old-code cleanup status, if a migration is involved
- next steps

Avoid committing local noise:

```text
result*
deployd-vm.qcow2
.claude/
source-code/**/__pycache__/
bigrock-vps-config
```
