# AGENTS.md — nix-homelab-one

Guidance for AI/coding agents working on the `nix-homelab-one` repository.

## Repository purpose

This repo is the declarative source for the homelab platform:

- `dawnstar`: private homelab/router node and main service host
- `vps`: public edge, Cloudflare/DDNS, WireGuard hub, and TCP 80/443 forwarder to `dawnstar`
- `deployd`: host-local candidate deploy/confirm/rollback substrate
- extension/app metadata and prototype lowering for gradual migration of services

Current deployed repo path on `dawnstar`:

```text
/home/tanmay/nix-homelab-one
```

Do not assume the old path `/home/tanmay/nix-homelab-config` is valid on `dawnstar`.

## Current design sources of truth

Start with:

- `docs/README.md` — documentation map and deprecated-doc status
- `docs/v1-architecture.md` — current platform architecture
- `docs/service-migration-plan.md` — service/app migration plan
- `docs/dawnstar-canary-deploy-checklist.md` — deployd canary procedure
- `docs/vm-testing-strategy.md` — VM-first testing ladder
- `docs/deployd-design.md` and `docs/deployd-socket-api.md` — deploy lifecycle/API
- `.pi/skills/mcp-user/SKILL.md` — operator-facing MCP endpoint/client/testing guide

Historical/deprecated docs are clearly marked. Do not use deprecated docs as authority when they conflict with the files above.

## Important safety rules

1. **No plaintext secrets**
   - Never commit, print, log, or paste token/secret values.
   - AI-facing secret flow is metadata-only request + trusted/write-only fulfillment.
   - Use logical secret names and runtime paths only.

2. **No direct production deploys by agents**
   - Do not run deployd, switch, restart, or mutate `dawnstar`/`vps` unless the human explicitly asks.
   - You may prepare commits/checks/docs.
   - If deployment is needed, provide exact commands and wait for operator approval.

3. **Use deployd for managed host deployment**
   - Do not recommend plain `nixos-rebuild switch` for managed rollout.
   - Managed deploy path is candidate-first:
     `homelab-deployd deploy -> verify -> confirm/rollback`.

4. **VM/test first**
   - Prefer small vertical slices.
   - Validate with Nix checks and the reusable `~/projects/nix/test-vm` path before real deploy when runtime behavior changes.

5. **Do not give AI broad host power**
   - No arbitrary SSH/root/shell workflows as the product path.
   - Use structured control-plane/deployd/action interfaces.

6. **Follow namespace boundaries**
   - `homelab.core.*` is protected platform-owned configuration.
   - `homelab.extension.*` is the extension/agent request surface.
   - `homelab.userManaged.*` is the constrained operator/dashboard overlay.
   - Extensions and AI-managed flows should request capabilities through `homelab.extension.*`; they should not directly mutate `homelab.core.*` internals unless the task is explicitly a reviewed core refactor.

## Repo layout

Key paths:

```text
flake.nix                                      # root flake
hosts/dawnstar/                               # dawnstar host config
hosts/dawnstar/agent-registry.nix             # stable agent-registry service on :8097
hosts/dawnstar/migrations/extensions-canary.nix # current extension canary enablement
hosts/vps/                                    # VPS/public edge config
homelab/ai-managed-module.nix                 # existing service catalog + legacy/manual services
homelab/ai-secrets.nix                        # secret request metadata, no values
core/                                         # protected control-plane/secrets/deploy interfaces
flakes/homelab-services/                     # reusable homelab service modules
flakes/homelab-orchestration/                # deployd/rollback/healthcheck
extensions/sources.json                       # approved extension source registry
extensions/instances/*.json                   # extension instances
extensions/packs/*/metadata.json              # pack metadata
extensions/ir/*.json                          # rendered Extension IR
schemas/extensions/*.schema.json              # extension schemas
schemas/actions/*.schema.json                 # trusted action schemas
actions/registry.json                         # trusted action metadata registry
tests/                                        # NixOS/eval checks
source-code/                                  # bespoke app sources
.pi/skills/mcp-user/SKILL.md                  # MCP user/client/test workflow guide
```

## MCP user/client workflow

Keep `.pi/skills/mcp-user/SKILL.md` updated whenever MCP server behavior changes. In the same slice that changes MCP endpoints, tools, access policy, auth/scopes, smoke-test request names, or client usage, update the skill's:

- endpoint URLs and access class
- expected read-only and write-capable tool lists
- Goose/client configuration notes
- safe read/write test prompts
- known persistent smoke-test request IDs
- warnings about unauthenticated LAN-only write access, secrets, deploy, restart, confirm, and rollback

Current endpoints for operator testing:

```text
read-only: https://homelab-mcp.mundus.in/mcp              access: lan+vpn
write:     https://homelab-mcp-extensions.mundus.in/mcp   access: lan, operator/dev-only until auth/scopes
```

Do not add approval/confirm/rollback/restart/shell/file tools to MCP without a reviewed auth/scope and trusted-action design.

## Current canary state

Current real canary enabled on `dawnstar`:

```text
agent-registry-canary
unit: extension-agent-registry-canary-app.service
port: 18091
host: agent-registry-canary.mundus.in
access: lan
secrets: none
auth: disabled for canary
```

Stable agent registry:

```text
unit: agent-registry.service
port: 8097
host: agents.mundus.in
source: hosts/dawnstar/agent-registry.nix
auth: disabled for now
```

Because agent-registry binds `0.0.0.0` and auth is disabled, raw ports `8097` and `18091` must not be opened directly in firewall rules. Access should go through the intended reverse-proxy paths.

## Adding a new app/extension

Prefer the extension path for new/migrated apps unless the service is clearly core/protected.

### 1. Decide lane

Use:

- **Core/protected** for router/firewall/VPN/deployd/control-plane/secrets/backups/Home Assistant base.
- **Extension/generic-app** for bounded app services with process + port + state + health + backup + secrets.
- **Trusted action** for AI-invoked operations that need service tokens internally.

If unsure, document the decision in `docs/service-migration-plan.md` and ask for review.

### 2. Add authoritative metadata

For an app `example-canary`, add/update:

```text
extensions/sources.json
extensions/instances/example-canary.json
extensions/packs/example/metadata.json
extensions/ir/example-canary.json
```

The IR should include, as applicable:

- service command and port
- `stateDirs`
- `secretRefs` using logical names
- `publishRequests` with `access = "lan" | "lan+vpn" | "public"`
- `healthChecks`
- `backupItems`

Public exposure requires explicit operator policy and careful review. Prefer LAN-only for canaries.

### 3. Validate schemas/cross-check

Add a check in `flake.nix` similar to existing authoritative checks, and run:

```bash
nix build .#checks.x86_64-linux.extension-schema-fixtures --no-link
nix build .#checks.x86_64-linux.extension-authoritative-<name> --no-link
```

### 4. Add an authoritative lowering proof

Add a test/eval proof like:

```text
tests/extensions-prototype-authoritative-<name>.nix
```

Assert generated:

- systemd unit name
- `ConditionPathExists` for pending secrets
- `LoadCredential` for runtime secrets
- secret request restartUnits
- publish metadata
- lowered health metadata
- backup metadata
- expected `ExecStart`/environment

Run:

```bash
nix build .#checks.x86_64-linux.extensions-prototype-authoritative-<name> --no-link
```

### 5. VM/test-vm runtime proof before Dawnstar deployment

For runtime behavior, use the running test VM when practical. Common pattern:

```bash
out=$(nix build <flake-or-temp-config>#nixosConfigurations.<vm>.config.system.build.toplevel --no-link --print-out-paths)
ssh -p 2222 dev@127.0.0.1 "sudo $out/bin/switch-to-configuration test"
```

Then verify service health with `systemctl`, `journalctl`, and local `curl`.

Restore the VM to base `devvm` afterward.

### 6. Enable only one canary at a time

Canary enablement lives in:

```text
hosts/dawnstar/migrations/extensions-canary.nix
```

Do not enable multiple new canaries at once unless explicitly approved.

## Trusted service actions

Trusted actions let AI perform bounded operations without reading service tokens.

Current schema/registry paths:

```text
schemas/actions/service-action-registry-v1alpha1.schema.json
actions/registry.json
scripts/invoke-service-action.py
```

Rules:

- AI supplies typed input only.
- Runner resolves logical secrets internally from trusted instance metadata.
- No token/path override from caller.
- Output must be sanitized and schema-bounded.
- Confirmation and audit policy belong in control-plane integration.

For new action prototypes:

1. Add action metadata/schema.
2. Add fake-server or VM proof if service is external/complex.
3. Assert no token in output.
4. Assert exact upstream method/path/body/header behavior.

Do not continue action work if current product priority is service migration/deploy readiness.

## Current namespace direction

During the namespace refactor, prefer these targets for new work and internal rewrites:

- `homelab.router` -> `homelab.core.network.router`
- `homelab.firewall` -> `homelab.core.network.firewall`
- `homelab.netns` -> `homelab.core.network.netns`
- `homelab.wireguard` -> `homelab.core.network.vpn.wireguard`
- `homelab.lanHttpsProxy` -> `homelab.core.ingress.lanProxy`
- `homelab.serviceRegistry` -> `homelab.core.serviceRegistry`
- `homelab.services` -> `homelab.core.publish`
- `homelab.edgeFirewall` -> `homelab.core.edge.firewall`
- `homelab.edgeHttpsGateway` -> `homelab.core.edge.httpsGateway`
- `homelab.secrets` -> `homelab.core.secrets.materialization`
- `homelab.aiSecrets.requests` -> `homelab.core.secrets.requests`
- `homelab.aiSecrets.pending` -> `homelab.core.secrets.pending`
- `homelab.aiSecrets.inventory` -> `homelab.core.secrets.inventory`
- `homelab.controlPlane` -> `homelab.core.controlPlane`
- `homelab.deployd` -> `homelab.core.deployd`
- `homelab.backups` -> `homelab.core.backups`
- `homelab.aiFirewall` -> `homelab.extension.firewallRequests`
- `homelab.extensionsPrototype` -> `homelab.extension.prototype`
- `homelab.home-assistant` -> `homelab.core.services.homeAssistant`
- `homelab.mqtt` -> `homelab.core.services.mqtt`
- `homelab.lan-dashboard` -> `homelab.core.services.lanDashboard`
- `homelab.databases` -> `homelab.core.data.databases`
- `homelab.nas` -> `homelab.core.storage.nas`
- `homelab.gpgAgent` -> `homelab.core.security.gpgAgent`
- `homelab.neovim` -> `homelab.core.operatorTools.neovim`
- `homelab.helloWorld` -> `homelab.core.fixtures.helloWorld`

Keep compatibility aliases while migrating; do not remove legacy paths in the same slice that introduces the new ones unless explicitly approved.
For the current core-services transition, canonical read-side references are preferred, but legacy option owners and some legacy host set-side assignments intentionally remain in place until a dedicated owner-move slice is approved.

## Core/protected changes

Core/protected areas include:

```text
core/**
flakes/homelab-orchestration/**
flakes/homelab-services/modules/homelab/router/**
flakes/homelab-services/modules/homelab/firewall/**
hosts/dawnstar/default.nix network/router/firewall sections
hosts/vps/**
secrets/**
```

For core changes:

1. Keep the diff small.
2. Explain risk and rollback behavior.
3. Add/update tests where possible.
4. Build affected host(s):

```bash
nix build .#nixosConfigurations.dawnstar.config.system.build.toplevel --no-link
nix build .#nixosConfigurations.vps.config.system.build.toplevel --no-link
```

5. If deployment is needed, use deployd for `dawnstar`; do not directly switch unless the human explicitly requests it.

## Publishing endpoints

Use `homelab.services` as the source for proxy/DNS/access metadata.

For bespoke/custom app code:

```nix
homelab.services.apps."app.mundus.in" = {
  access = "lan"; # or "lan+vpn" / "public"
  upstream = "http://127.0.0.1:PORT";
  websockets = false;
};
```

For existing packaged services:

```nix
homelab.services.services."service.mundus.in" = {
  access = "lan";
  upstream = "http://127.0.0.1:PORT";
};
```

Access meanings:

- `lan`: trusted local networks only
- `lan+vpn`: local + VPN
- `public`: public Cloudflare DNS/edge path

Public services affect `vps` via derived `homelab.services.publicHosts`, so build both `dawnstar` and `vps` when adding a public host.

## Secrets

Use metadata-only requests. Never put values in JSON/Nix/docs/tests.

Extension secrets should appear as:

```json
"logicalSecrets": {
  "logical-name": "concrete-runtime-secret-name"
}
```

and IR service refs:

```json
"secretRefs": [
  {
    "logicalName": "logical-name",
    "secretId": "concrete-runtime-secret-name"
  }
]
```

Runtime consumption should use systemd credentials:

```text
$CREDENTIALS_DIRECTORY/<logicalName>
```

For Dawnstar-local fulfillment, a trusted Dawnstar agent may be used only as metadata/info/write-only executor. Do not ask it to paste secret values into chat.

## Deploying to Dawnstar

Preferred deploy flow from `dawnstar`:

```bash
cd /home/tanmay/nix-homelab-one
homelab-deployd request --action deploy --params '{"flake":"/home/tanmay/nix-homelab-one","host":"dawnstar"}'
homelab-deployd request --action status
```

Verify the candidate, then:

```bash
homelab-deployd request --action confirm --params '{"deploymentId":"<id>"}'
```

Rollback if needed:

```bash
homelab-deployd request --action rollback --params '{"deploymentId":"<id>"}'
```

Do not use plain `nixos-rebuild switch` for normal managed rollout.

## Common validation commands

```bash
nix build .#checks.x86_64-linux.extension-schema-fixtures --no-link
nix build .#checks.x86_64-linux.extension-authoritative-agent-registry-canary --no-link
nix build .#checks.x86_64-linux.extensions-prototype-authoritative-agent-registry-canary --no-link
nix build .#checks.x86_64-linux.extension-authoritative-nfc-music-proxy-canary --no-link
nix build .#checks.x86_64-linux.extensions-prototype-authoritative-nfc-music-proxy-canary --no-link
nix build .#nixosConfigurations.dawnstar.config.system.build.toplevel --no-link
nix build .#nixosConfigurations.vps.config.system.build.toplevel --no-link
```

For deployment health on Dawnstar:

```bash
homelab-deployd request --action healthcheck --params '{"healthProfiles":["base","router","ingress","vpn","services"]}'
```

## Current migration order

Near-term sequence:

1. Verify stable `agent-registry` and `agent-registry-canary` on `dawnstar`.
2. Enable and validate `nfc-music-proxy-canary` with safe token flow.
3. Migrate/canary `wellness` with minimal DB strategy, keeping PostgreSQL provisioning core-owned initially.
4. After those are proven, harden the extension path and proceed to broader service migrations.

Avoid starting broad media/Radarr work until the above deploy path is solid.

## Commit guidance

Use focused Conventional Commits, for example:

```text
feat(extensions): add <app> canary metadata
test(extensions): prove authoritative <app> lowering
feat(dawnstar): enable <app> canary
docs(dawnstar): update canary deploy checklist
```

Do not sweep unrelated local artifacts into commits. Common local noise to avoid:

```text
result*
deployd-vm.qcow2
.claude/
source-code/**/__pycache__/
bigrock-vps-config
```
