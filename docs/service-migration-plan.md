# Service migration plan

This plan describes how existing homelab services should move from ad-hoc/core-managed configuration into the v1 model:

- protected core services stay core-owned
- approved app packs describe generic services
- trusted service action tools provide bounded AI operations using secrets internally
- all rollout remains VM/test-vm first, then deployd

Status terms:

- **Core/protected**: should remain first-party NixOS config in v1.
- **Extension candidate**: can move into the approved pack/instance model.
- **Action candidate**: should expose useful AI tools through trusted action runners, not by giving AI secret read access.
- **Later / blocked**: defer until prerequisites are ready.

---

## Migration principles

1. **Do not migrate everything at once.** Each migration is a vertical slice with VM/test-vm validation.
2. **Keep core safe.** Router, firewall, VPN, deployd, control-plane, secrets, backups, and Home Assistant base config stay protected.
3. **Use approved packs for bounded apps.** Apps with service process + ports + state dirs + secrets + publish metadata are good candidates.
4. **Use trusted actions for helpful operations.** AI should invoke typed tools like `media.radarr.request_movie`; it should not read API keys.
5. **Deploy must tolerate pending secrets.** Secret-dependent services should skip cleanly until secrets are fulfilled, then start/restart via allowlisted `restartUnits`.
6. **No production enablement until proven.** New packs/actions are VM/test-vm first, then deployd canary.
7. **Clean up old hand-written config after cutover.** Keep the old production definition during the canary phase, but once the canary is proven and production cutover is complete, remove or disable the old hand-written service/publication/backup/helper definitions in the same or immediate follow-up commit.

---

## Current service inventory and target lane

| Service / component | Current role | Target lane | Priority | Notes |
| --- | --- | --- | --- | --- |
| `homelab-deployd` | deployment/rollback authority | Core/protected | N/A | Never extension-managed. |
| Control plane / dashboard | management API/UI | Core/protected | N/A | Owns policy, action registry, secret fulfillment. |
| Router/dnsmasq/firewall/netns/wireguard | network substrate | Core/protected | N/A | Capability provider only. |
| Secrets interface / SOPS | secret metadata + materialization | Core/protected | N/A | AI never reads plaintext. |
| Backup framework | backup capability provider | Core/protected | N/A | Extensions emit backup metadata into this. |
| Home Assistant | protected home automation | Core/protected in v1 | Later | Only read-only MCP/observability in v1. |
| MQTT / Mosquitto | capability broker | Core/protected | Later | Apps may request MQTT capability later. |
| PostgreSQL | capability broker | Core/protected | Medium | Extensions may request databases later; do not migrate DB engine. |
| LAN dashboard / HA status page | operational UI | Core/protected or trusted plugin | Later | Decide if management-critical before migrating. |
| `ttyd` terminal | privileged operator access | Core/protected | Later | Not an app-pack candidate unless heavily constrained. |
| `wg-onboard` | VPN onboarding/control path | Core/protected | Later | Management/security sensitive. |
| `pi-remote-web-ui` | app UI, possibly management-adjacent | Extension candidate after review | Medium | Decide whether management-critical. |
| `wellness` | custom app | Extension candidate | Done prototype / next real migration | First generic-app candidate. |
| `nfc-music-proxy` | custom app + token-protected API | Extension + action candidate | Done prototype / next real migration | Also ideal first trusted action tool pack. |
| Forgejo | Git hosting | Extension or trusted plugin candidate | Medium | Stateful, DB-backed; migrate after generic app + DB capability semantics mature. |
| NZBGet | media downloader | Extension candidate + action backend | Medium | Needs media permissions and state backup. |
| Radarr | media manager | Extension candidate + action candidate | High for actions, medium for service migration | First Radarr action can precede service migration. |
| Lidarr | media manager | Extension candidate + action candidate | Medium | Similar to Radarr after pattern is proven. |
| Prowlarr | indexer manager | Extension candidate + action candidate | Medium | Handles indexer API keys; careful secret/action policy. |
| slskd | Soulseek daemon | Extension candidate | Medium/late | Secret env + NAS/media permissions; keep public exposure closed. |
| `slskd-import` | import/tag helper | Trusted action or companion service | Medium/late | Could become a bounded media action/automation. |
| MiniDLNA | DLNA server for Denon/native browsing | Core/protected initially | Medium | Keep core-owned in the first music migration; tied to NAS mount and LAN/upstream networking. |
| Music Assistant | media playback/control service for `music.mundus.in` | Core-adjacent staged extension candidate + action candidate | Active planning | Existing service stays in place first; avoid direct cutover until netns/provider/state complexity is isolated. |
| Beets helper scripts | music library tooling | Trusted action candidate | Medium | Good for typed actions: import/tag/create playlist. |
| `sync-ma-playlists` / `create-music-playlist` | media helper scripts | Trusted action candidate / possible first music canary | High | Safest first music-area migration target if full Music Assistant canary is too risky. |
| Hello world/test service | demo | Remove or keep as test fixture | Low | Not product-critical. |

---

## Recommended migration order

### Phase 0 — Baseline safety and documentation

Status: mostly done.

- Keep deployd/control-plane VM checks green.
- Document trusted service action model in `docs/v1-architecture.md`.
- Keep all extension lowerer work prototype/test-only.
- Use `~/projects/nix/test-vm` for fast deploy-like activation checks before relying on NixOS tests only.

### Phase 1 — Finish generic-app migration primitives

Status: prototype mostly done.

Required primitives:

- service lowering to systemd
- state directory lowering
- LAN publish lowering
- secret request inventory
- write-only secret fulfillment
- runtime consumption through systemd credentials
- pending-secret skip/start semantics
- health metadata lowering
- backup inventory lowering
- safe identifier/path validation

Exit criteria:

- `wellness` and `nfc-music-proxy` shaped tests pass.
- test-vm activation succeeds with pending secrets.
- no real host imports the prototype lowerer yet.

### Phase 2 — Real `wellness` migration

Goal: move the actual wellness app from `homelab/ai-managed-module.nix` into an approved pack/instance path.

Steps:

1. Define authoritative pack metadata for wellness.
2. Define instance config for `wellness-main`.
3. Render Extension IR from the real package/runtime shape.
4. Include:
   - API service and web/frontend service if both remain separate
   - PostgreSQL dependency/capability metadata, or keep DB provisioning core-owned for first pass
   - state/backup metadata for wellness data
   - LAN+VPN publish request for `wellness.mundus.in`
   - health check for the web/API endpoint
5. Test in VM/test-vm.
6. Compare generated service/publish/backup inventory with current hand-written config.
7. Only then replace the hand-written wellness services on a real host via deployd canary.

Risks / decisions:

- How generic-app lane represents database dependencies.
- Whether wellness remains a two-service app or a single generated app with companion init service.

### Phase 3 — Real `nfc-music-proxy` migration

Goal: move `nfc-music-proxy.service`, publish metadata, backup item, and direct LAN port policy into the approved pack/instance path.

Steps:

1. Define real pack metadata for `nfc-music-proxy`.
2. Define instance config with logical secrets:
   - `proxy-token` -> `nfc-music-proxy-token`
   - possibly `music-assistant-token` if the app continues to call Music Assistant directly
3. Render IR with:
   - service command using the real `proxy.py`
   - state dir `data`
   - secret refs
   - health check `/health`
   - publish request `nfc-player.mundus.in`
   - backup item for tag bindings
4. Validate direct LAN/firewall requirement for ESP32 clients.
5. Test pending-secret and fulfilled-secret paths in test-vm.
6. Deploy behind existing endpoint only after current service parity is proven.

Risks / decisions:

- Whether direct HTTP LAN port remains a core firewall exception or extension publish capability.
- Whether Music Assistant token is a separate secret ref in the extension pack.

### Phase 4 — Trusted action registry prototype

Goal: preserve helpful AI actions that use service tokens without letting AI read those tokens.

Initial candidates:

1. `media.nfc-music-proxy.list_tags`
2. `media.nfc-music-proxy.bind_tag`
3. `radarr.search_movie`
4. `radarr.request_movie`

Steps:

1. Define a trusted action schema:
   - id
   - service/instance owner
   - input schema
   - output schema
   - required secret refs
   - allowed upstream endpoint/methods
   - scope
   - confirmation policy
   - audit fields
2. Implement a test action runner that injects secrets via credentials.
3. For Radarr, use a fake Radarr server in VM before touching the real service.
4. Expose through control-plane first, MCP facade later.
5. Migrate current direct-secret helper workflows into trusted actions.

Exit criteria:

- AI can request a movie through a typed tool.
- AI never receives the Radarr API key.
- Audit shows actor/action/sanitized args/result.

### Phase 5 — Media automation service migration

Goal: migrate media services once action and storage/permission patterns are proven.

Suggested order:

1. Radarr action tools against existing service.
2. Radarr service migration.
3. Lidarr action/service migration.
4. Prowlarr migration.
5. NZBGet migration.
6. slskd + slskd-import migration.

Why this order:

- Radarr action flow proves the desired “AI does helpful task with token internally” model.
- Radarr/Lidarr/Prowlarr/NZBGet share storage and app-state patterns.
- slskd has additional public-network and media import concerns; defer until the media pattern is mature.

Common requirements:

- media group permissions
- NAS mount requirements
- state backup metadata
- no public exposure by default
- API tokens as secret refs
- action tools for common operations

### Phase 6 — Forgejo migration

Goal: migrate Forgejo only after DB/stateful app semantics are mature.

Steps:

1. Keep current Forgejo core-managed until generic DB/state backup semantics are proven.
2. Define pack with service, DB dependency, state path, admin bootstrap secret, health check.
3. Test restore and admin bootstrap behavior in VM.
4. Consider trusted actions:
   - create repo
   - list repos
   - create deploy key
   - never expose admin token/password to AI

### Phase 7 — Music server / Music Assistant migration

Current inventory on `dawnstar`:

### Actual runtime inventory by component

| Component | Current runtime shape | Current publication / reachability | State / backup | Important dependencies / notes |
| --- | --- | --- | --- | --- |
| `music-assistant.service` | `services.music-assistant.enable = true`; providers include AirPlay/Chromecast/DLNA/filesystem/HA/HEOS; runs inside `NetworkNamespacePath = "/run/netns/homelab"`; `SupplementaryGroups = [ "media_users" ]` | `music.mundus.in` -> `http://10.27.0.2:8095`, `access = "lan+vpn"`, `websockets = true`; effective netns ports are `8095` (frontend/API/WebSocket) and `8097` (streams) | `/var/lib/music-assistant`; backed up by `homelab.backups.items.music-assistant` | `RequiresMountsFor = /mnt/nas/media/Music`; `requires = [ "homelab-netns.service" ]`; `after/wants = [ "home-assistant.service" "minidlna.service" ]`; bind-mounted resolv.conf uses `10.27.0.1` DNS inside the netns |
| `minidlna.service` | `services.minidlna.enable = true`; friendly name `Dawnstar Music`; media root `A,/mnt/nas/media/Music`; `root_container = "M"`; `network_interface = "br-lan,enp4s0"`; `SupplementaryGroups = [ "media_users" ]` | direct DLNA, not reverse-proxied; TCP `8200` open on LAN/upstream/VPN, UDP SSDP `1900` open on LAN/upstream only | indexes `/mnt/nas/media`; no separate extension-managed backup item today | bound to `mnt-nas-media.mount`; `RequiresMountsFor = /mnt/nas/media`; stays core-owned initially for Denon/native browsing |
| `sync-ma-playlists` wrapper | shell wrapper around `scripts/sync-ma-minidlna-playlists.py`; defaults: `--target root --prune-non-target --restart-minidlna --wait-music-assistant` | local operator/helper command only | no dedicated state beyond playlist files it normalizes under `/mnt/nas/media/Music` and optional MA internal playlist sources | token lookup: `MUSIC_ASSISTANT_TOKEN`, then `/run/secrets/music-assistant-token`; restarts `minidlna.service`; waits for Music Assistant API when requested |
| `create-music-playlist` wrapper | local shell helper that writes `/mnt/nas/media/Music/<playlist>.m3u` then invokes `sync-ma-playlists` | local operator/helper command only | writes playlist files directly into the NAS music tree | validates tracks stay under `/mnt/nas/media/Music`; currently the safest bounded music workflow to wrap first |

### Current secrets / state expectations

- `/run/secrets/music-assistant-token` is used by external helpers/callers such as `nfc-music-proxy` and playlist sync tooling; it is **not** the boot-time contract for the current Music Assistant service.
- `/run/secrets/home_assistant_long_lived_token` exists as a core SOPS-backed HA token for local helper/provider setup.
- Music Assistant provider and HA integration state are effectively part of `/var/lib/music-assistant` and should be treated as restored state, not casually re-rendered in the first canary.
- The current deployd `services` profile does **not** explicitly check `music-assistant.service`; the most meaningful externally visible surface today is still `music.mundus.in` and Music Assistant's API behavior.

Boundary decision for the first music migration:

What stays core/protected initially:

- `home-assistant.service`
- `homelab-netns.service` and the `homelab` network namespace
- NAS mounts under `/mnt/nas/*`
- `minidlna.service`
- existing production `music-assistant.service`
- current `music.mundus.in` production publication

What can move into extension/canary metadata later:

- a bounded music helper/canary service in front of or alongside the existing Music Assistant APIs
- health metadata for that helper/canary
- backup metadata for its isolated state, if any
- optional secret metadata only if the chosen helper needs an MA token
- only after that proof, a later isolated Music Assistant service canary with separate state/hostname/port if still needed

Recommended first canary option: **Option C — migrate/extension-wrap a simpler music helper first**, specifically the playlist sync / playlist creation workflow around existing Music Assistant + MiniDLNA.

Why this is the safest first slice:

- it proves the music-area extension path without duplicating the full Music Assistant provider/state graph
- it avoids immediate migration of netns wiring, MA stream port behavior, HA provider pairing, and existing library/player state
- it fits the current repo reality: `sync-ma-playlists` and `create-music-playlist` already exist as bounded music operations with clear NAS and token contracts
- it keeps `music.mundus.in` and the existing `music-assistant.service` untouched while we learn the right shape for music-domain extension metadata

Why not Option A first:

- a full Music Assistant canary would need isolated state, non-conflicting publish/port strategy, and a deliberate story for HA provider configuration, filesystem provider state, players, and stream port behavior
- even if it can start on an alternate port, proving meaningful parity without cross-contaminating `/var/lib/music-assistant` is much more complex than the agent-registry or NFC canaries

Proposed first music canary shape:

- candidate identity: `music-playlists-canary` or similar helper-focused instance
- access: LAN-only
- isolated canary state if needed, but preferably stateless or tiny-state
- NAS root remains `/mnt/nas/media/Music` (core-owned mount)
- secret flow:
  - no secret if the first canary only proves filesystem-side playlist generation/normalization
  - add `music-assistant-token` later only if the helper must trigger MA playlist sync via API
- cutover criteria for any later full Music Assistant canary:
  - isolated state path
  - explicit handling for HA provider configuration
  - explicit handling for filesystem/NAS provider state
  - non-conflicting canary hostname/port (for example `music-canary.mundus.in` or `music-assistant-canary.mundus.in`)
  - backup coverage for canary state
  - deployd verification that the existing production Music Assistant remains healthy throughout
- cleanup policy for music migrations:
  - during helper/canary slices, keep the existing `music-assistant.service`, `music.mundus.in` publication, MiniDLNA config, NAS/core config, and ad-hoc helper wrappers in place
  - after a new music workflow or service path is proven and the production cutover is complete, remove the superseded hand-written definitions promptly
  - future cleanup candidates include old hand-written Music Assistant service overrides, old `homelab.backups.items.music-assistant`, old `homelab.services.services."music.mundus.in"`, and old `sync-ma-playlists` / `create-music-playlist` wrappers once their replacement path is tested and documented

### Planning metadata skeletons (non-authoritative)

These are planning skeletons for the next music migration slices. They are not yet authoritative source files and should not be deployed as-is.

#### 1. Helper-first skeleton: `music-playlists-canary`

This stays aligned with the current bounded-helper strategy and can later be upgraded from the metadata-only proof to a real wrapper around the playlist sync/create workflow.

```json
{
  "packId": "music-playlists",
  "instanceId": "music-playlists-canary",
  "targetHost": "dawnstar",
  "settings": {
    "mediaRoot": "/mnt/nas/media/Music",
    "playlistOutputDir": "/mnt/nas/media/Music",
    "listenPort": 18110,
    "mode": "metadata-only-now-then-real-wrapper"
  },
  "publish": {
    "host": "music-playlists-canary.mundus.in",
    "access": "lan"
  },
  "notes": [
    "keep NAS mount core-owned",
    "start without MA token if proving filesystem-only workflow",
    "add music-assistant-token only when MA API-trigger parity is needed"
  ]
}
```

#### 2. Full-service planning skeleton: `music-assistant-canary`

This captures the shape of a later full Music Assistant extension canary without enabling it yet.

```json
{
  "packId": "music-assistant",
  "instanceId": "music-assistant-canary",
  "targetHost": "dawnstar",
  "enabled": false,
  "settings": {
    "listenPort": 18095,
    "streamPort": 18097,
    "publishHost": "music-assistant-canary.mundus.in",
    "publishAccess": "lan",
    "networkNamespacePath": "/run/netns/homelab",
    "resolver": "10.27.0.1",
    "musicRoot": "/mnt/nas/media/Music",
    "stateRoot": "/var/lib/music-assistant-canary",
    "providersMode": "restore-state-first"
  },
  "notes": [
    "treat provider and HA integration state as restored data, not first-render config",
    "keep current production music.mundus.in and music-assistant.service untouched during canary",
    "confirm the real MA health endpoint in VM before finalizing healthChecks"
  ]
}
```

Expected IR shape for that later canary:
- one `app` service with ports for UI/API and stream traffic
- one `data` stateDir mapped to isolated Music Assistant canary state
- publish request for the canary host only
- backup item for the isolated canary state
- no `secretRefs` unless a future renderer proves a real boot-time secret contract beyond restored state

#### 3. MiniDLNA boundary skeleton: keep core, model as prerequisite

MiniDLNA should **not** become the first music extension. For the current migration plan, treat it as a core prerequisite for any music helper or Music Assistant canary.

```text
core prerequisite only:
- service: minidlna.service
- media root: /mnt/nas/media/Music
- direct TCP port: 8200
- direct UDP discovery: 1900 on LAN/upstream
- no reverse-proxy publication
```

This keeps the first extension metadata focused on the helper path and avoids mixing DLNA/firewall/core-network ownership into the first app migration slice.

Home Assistant remains core/protected in v1:

- only read-only MCP/observability by default
- any write/control path remains a separate policy decision and is not part of the first music migration

---

## Per-service migration checklist

For each candidate service, collect:

1. **Current service definition**
   - unit names
   - users/groups
   - ports
   - environment variables
   - files/state directories
   - network namespace or firewall needs

2. **Publish metadata**
   - hostnames
   - access class: localhost, LAN, LAN+VPN, public
   - websocket needs
   - TLS/redirect exceptions

3. **Secrets**
   - logical secret names
   - concrete secret ids
   - runtime paths
   - restart/reload units
   - whether AI needs a trusted action using the secret

4. **State and backup**
   - state paths
   - services to stop/start during backup/restore
   - recovery notes

5. **Health checks**
   - local endpoint or process check
   - expected status/body
   - whether missing secrets should make service pending, not failed

6. **Actions**
   - useful AI operations
   - input/output schemas
   - confirmation policy
   - audit fields

7. **Validation**
   - schema validation
   - test-vm activation
   - NixOS VM check
   - deployd canary

---

## Sample Extension IR patterns

These examples are illustrative contracts for pack authors and reviewers. They are not production source of truth yet; the authoritative files should live under the approved source/instance/pack paths once each migration is implemented.

### `wellness` sample IR

```json
{
  "apiVersion": "extension-ir/v1alpha1",
  "kind": "ExtensionIR",
  "instanceId": "wellness-main",
  "services": [
    {
      "name": "app",
      "runtime": {
        "type": "package-command",
        "command": [
          "/run/current-system/sw/bin/wellness-api"
        ]
      },
      "ports": [
        {
          "name": "http",
          "containerPort": 8081,
          "protocol": "tcp"
        }
      ],
      "stateDirs": [
        {
          "logicalName": "data",
          "purpose": "application state and uploads"
        }
      ],
      "secretRefs": [
        {
          "logicalName": "app-env",
          "secretId": "wellness-app-env"
        }
      ]
    }
  ],
  "publishRequests": [
    {
      "host": "wellness.mundus.in",
      "service": "app",
      "portName": "http",
      "access": "lan+vpn"
    }
  ],
  "healthChecks": [
    {
      "type": "http",
      "service": "app",
      "portName": "http",
      "path": "/health",
      "expect": 200
    }
  ],
  "backupItems": [
    {
      "service": "app",
      "stateDir": "data",
      "recoveryNote": "restore wellness data and database dump before starting the service"
    }
  ]
}
```

Open design point: the real wellness app currently uses PostgreSQL. The first migration can either keep PostgreSQL provisioning core-owned or extend the pack contract with a typed database capability request.

### `nfc-music-proxy` sample IR

```json
{
  "apiVersion": "extension-ir/v1alpha1",
  "kind": "ExtensionIR",
  "instanceId": "nfc-music-proxy-main",
  "services": [
    {
      "name": "app",
      "runtime": {
        "type": "package-command",
        "command": [
          "/run/current-system/sw/bin/run-nfc-music-proxy-real"
        ]
      },
      "ports": [
        {
          "name": "http",
          "containerPort": 8090,
          "protocol": "tcp"
        }
      ],
      "stateDirs": [
        {
          "logicalName": "data",
          "purpose": "NFC tag mapping state"
        }
      ],
      "secretRefs": [
        {
          "logicalName": "proxy-token",
          "secretId": "nfc-music-proxy-token"
        },
        {
          "logicalName": "music-assistant-token",
          "secretId": "music-assistant-token"
        }
      ]
    }
  ],
  "publishRequests": [
    {
      "host": "nfc-player.mundus.in",
      "service": "app",
      "portName": "http",
      "access": "lan+vpn"
    }
  ],
  "healthChecks": [
    {
      "type": "http",
      "service": "app",
      "portName": "http",
      "path": "/health",
      "expect": 200
    }
  ],
  "backupItems": [
    {
      "service": "app",
      "stateDir": "data",
      "recoveryNote": "restore tags.json before starting the service so tag-to-media bindings persist"
    }
  ]
}
```

Open design point: ESP32 clients currently use direct plain HTTP. The migration must preserve that direct LAN path intentionally, rather than accidentally forcing HTTPS redirects.

### Radarr sample IR

```json
{
  "apiVersion": "extension-ir/v1alpha1",
  "kind": "ExtensionIR",
  "instanceId": "radarr-main",
  "services": [
    {
      "name": "app",
      "runtime": {
        "type": "package-command",
        "command": [
          "/run/current-system/sw/bin/radarr"
        ]
      },
      "ports": [
        {
          "name": "http",
          "containerPort": 7878,
          "protocol": "tcp"
        }
      ],
      "stateDirs": [
        {
          "logicalName": "config",
          "purpose": "Radarr database and configuration"
        }
      ],
      "secretRefs": [
        {
          "logicalName": "api-key",
          "secretId": "radarr-api-key"
        }
      ]
    }
  ],
  "publishRequests": [
    {
      "host": "radarr.mundus.in",
      "service": "app",
      "portName": "http",
      "access": "lan"
    }
  ],
  "healthChecks": [
    {
      "type": "http",
      "service": "app",
      "portName": "http",
      "path": "/ping",
      "expect": 200
    }
  ],
  "backupItems": [
    {
      "service": "app",
      "stateDir": "config",
      "recoveryNote": "restore Radarr config/database before starting the service so library state and download client links are preserved"
    }
  ]
}
```

Open design points: Radarr also needs NAS/media paths and downloader integration. Those should be represented as explicit storage/capability requirements before real service migration.

### Media helper actions without service migration

Some scripts, such as playlist creation or beets import helpers, may not need a full service IR. They can be represented first as trusted service actions owned by an existing service capability pack. Example owner: `music-library-tools-main` with no long-running service and only action metadata.

---

## Sample trusted action tool contracts

Trusted action contracts are the bridge between helpful AI workflows and secret-safe execution. They are intentionally narrower than shell scripts.

### Common action schema shape

```json
{
  "apiVersion": "homelab.actions/v1alpha1",
  "kind": "ActionTool",
  "id": "media.radarr.request_movie",
  "owner": {
    "kind": "extension-instance",
    "id": "radarr-main"
  },
  "description": "Request a movie download through Radarr",
  "scope": "media:request:radarr",
  "confirmation": {
    "required": "policy",
    "reason": "queues a media download"
  },
  "secretRefs": [
    {
      "logicalName": "api-key",
      "credentialName": "radarr-api-key"
    }
  ],
  "inputSchema": {},
  "outputSchema": {},
  "audit": {
    "includeArgs": ["title", "year", "qualityProfile", "rootFolder"],
    "excludeArgs": [],
    "includeResult": ["radarrId", "status"]
  }
}
```

The concrete schema can be JSON Schema. The important rule is that secrets are referenced only by logical name and injected into the runner; they are never accepted from or returned to the AI.

### `nfc-music-proxy` exposed tools

Recommended first tool pack because the app and token path are already VM-tested.

#### `media.nfc-music-proxy.list_tags`

Purpose: list configured NFC tag bindings.

AI input:

```json
{}
```

Sanitized output:

```json
{
  "ok": true,
  "tags": {
    "04-a1-b2-c3": {
      "type": "playlist",
      "uri": "library://playlist/123",
      "player_id": "denon-test"
    }
  }
}
```

Policy:

- scope: `actions:read:nfc-music-proxy`
- confirmation: not required
- secret: `proxy-token`, injected internally
- audit: actor, action id, tag count

#### `media.nfc-music-proxy.bind_tag`

Purpose: bind an NFC tag to a Music Assistant URI.

AI input:

```json
{
  "tag_id": "04-a1-b2-c3",
  "type": "playlist",
  "uri": "library://playlist/123",
  "player_id": "denon-test"
}
```

Sanitized output:

```json
{
  "ok": true,
  "tag_id": "04-a1-b2-c3",
  "status": "bound"
}
```

Policy:

- scope: `actions:write:nfc-music-proxy`
- confirmation: optional for create/update, required for delete
- allowed endpoint: `POST /tag/<tag_id>` on the local proxy only
- audit: sanitized tag id, type, uri, player id

#### `media.nfc-music-proxy.delete_tag`

Purpose: remove a tag binding.

Policy:

- scope: `actions:write:nfc-music-proxy`
- confirmation: required
- audit: tag id and result

### Radarr exposed tools

Radarr actions prove the desired media automation model while keeping the Radarr API key hidden from AI.

#### `media.radarr.search_movie`

AI input:

```json
{
  "title": "Arrival",
  "year": 2016
}
```

Sanitized output:

```json
{
  "ok": true,
  "matches": [
    {
      "title": "Arrival",
      "year": 2016,
      "tmdbId": 329865,
      "radarrId": null,
      "alreadyInLibrary": false
    }
  ]
}
```

Policy:

- scope: `actions:read:radarr`
- confirmation: not required
- allowed endpoint: Radarr movie lookup/search endpoint
- audit: title/year and number of matches

#### `media.radarr.request_movie`

AI input:

```json
{
  "tmdbId": 329865,
  "title": "Arrival",
  "year": 2016,
  "qualityProfile": "1080p",
  "rootFolder": "/mnt/nas/media/Movies",
  "monitored": true,
  "searchForMovie": true
}
```

Sanitized output:

```json
{
  "ok": true,
  "title": "Arrival",
  "year": 2016,
  "radarrId": 123,
  "status": "queued"
}
```

Policy:

- scope: `media:request:radarr`
- confirmation: policy-controlled; recommended if confidence is low or request is outside allowlisted quality/root folder
- allowed root folders and quality profiles must be configured by the operator
- audit: title, year, tmdb id, root folder, quality profile, result id/status
- secret: Radarr API key injected internally

#### `media.radarr.get_queue`

Purpose: read current queue/status.

Policy:

- scope: `actions:read:radarr`
- confirmation: not required
- output should redact filesystem paths unless the caller has elevated diagnostics scope

### Music Assistant exposed tools

Start with read and allowlisted playback actions against the existing service before migrating Music Assistant itself.

Candidate tools:

- `music-assistant.search_library`
- `music-assistant.list_players`
- `music-assistant.play_media`
- `music-assistant.create_playlist`

Policy:

- playback actions should be limited to allowlisted players
- playlist creation should audit playlist name and track ids
- do not expose the Music Assistant token

### Beets / playlist helper exposed tools

Candidate tools:

- `music-library.create_playlist`
- `music-library.sync_playlists`
- `music-library.import_downloaded_track`

Policy:

- input paths must be under allowlisted media roots
- output should include changed files/counts, not broad directory listings
- destructive retag/move operations should be audited and may require confirmation

---

## Action runner implementation options

Use the smallest safe runner that satisfies the action.

### Option A: control-plane internal handler

Best for simple HTTP API calls such as Radarr search or nfc tag list.

Pros:

- low latency
- easy JSON schema validation
- simple audit path

Cons:

- control-plane needs access to action credentials
- action code must be carefully reviewed because it runs in a privileged policy service

### Option B: systemd oneshot runner with credentials

Best for sensitive write actions or scripts that already exist as CLIs.

Shape:

```text
control-plane validates input
  -> writes bounded request JSON to private runtime dir
  -> starts systemd-run / oneshot unit with LoadCredential
  -> runner reads request JSON + credentials
  -> runner writes sanitized result JSON
  -> control-plane returns result and records audit
```

Pros:

- strong process boundary
- credentials scoped to short-lived unit
- easier to apply sandboxing

Cons:

- slower
- more plumbing

### Option C: existing service-native API only

For services like `nfc-music-proxy`, the action runner can simply call the local service API with its token. This is often the best first step because the service already owns the operation semantics.

---

## Tool migration checklist

For each exposed tool:

1. Define action id and owner service.
2. Define JSON input/output schema.
3. Define required secret refs.
4. Define allowed upstream endpoints/methods.
5. Define confirmation policy.
6. Define audit fields.
7. Implement fake-server VM test if the real service is external or complex.
8. Implement test-vm activation/use test.
9. Expose through control-plane.
10. Expose through MCP only after control-plane policy and audit are in place.

---

## Starting real migration on `dawnstar`

The migration should reach `dawnstar` as controlled canaries, not by replacing existing hand-written services in one deploy. The practical target is:

```text
test-vm proof
  -> dawnstar build-only preflight
  -> dawnstar shadow/canary service on alternate hostname/port
  -> operator verification
  -> deployd confirm
  -> production cutover
  -> remove old hand-written service
```

### Production safety gates before importing the lowerer

Before any extension-lowered service is enabled on `dawnstar`, make the lowerer safe to import into a production host with `enable = false`.

Required first code slice:

1. Make `homelab.extensionsPrototype` lazy when disabled, so `cfg.irFile` is not read unless `cfg.enable = true`.
2. Add `homelabModules.extensions-prototype` to the `dawnstar` module list in `flake.nix`.
3. Add a disabled host-local migration file, for example `hosts/dawnstar/migrations/extensions-canary.nix`.
4. Build `dawnstar` to prove the import is inert:

   ```bash
   cd /home/tanmay/projects/nix/nix-homelab-config/nix-homelab-config
   nix build .#nixosConfigurations.dawnstar.config.system.build.toplevel --no-link
   ```

5. Do not deploy yet if this changes anything outside option availability.

After that slice, `dawnstar` can safely carry the extension machinery without running extension services.

### Dawnstar canary pattern

For each real service migration, add a temporary canary instance that does not collide with the existing service.

Canary requirements:

- unique `instanceId`, for example `wellness-canary` or `nfc-music-proxy-canary`
- unique systemd unit name generated from that instance id
- unique local listen port if the old service is still running
- unique hostname, for example:
  - `wellness-canary.mundus.in`
  - `nfc-player-canary.mundus.in`
- separate test state directory unless deliberately testing restore/import
- secret refs fulfilled through metadata/write-only flow, never by exposing plaintext to AI
- health check and backup metadata visible before production cutover

The old service remains active during this phase. The canary proves the generated unit, publish metadata, secrets, and health checks work on the real host.

### Minimal Dawnstar migration module shape

Use a small host-local migration file rather than mixing canary config into the large host file.

Suggested path:

```text
hosts/dawnstar/migrations/extensions-canary.nix
```

Initial shape:

```nix
{lib, ...}: {
  # Keep false until the specific canary IR is ready and test-vm has passed.
  homelab.extensionsPrototype.enable = false;
}
```

When enabling one canary:

```nix
{...}: {
  homelab.extensionsPrototype = {
    enable = true;
    instanceId = "nfc-music-proxy-canary";
    registryFile = ../../../extensions/sources.json;
    instancesDir = ../../../extensions/instances;
    packMetadataFile = ../../../extensions/packs/nfc-music-proxy/metadata.json;
    irFile = ../../../extensions/ir/nfc-music-proxy-canary.json;
  };
}
```

Notes:

- The current prototype lowerer handles one IR document. Do one real canary at a time until multi-instance lowering exists.
- The relative paths above are illustrative; use actual authoritative paths when pack/IR files are added.
- Keep production host imports explicit so reviewers can see exactly when a canary is enabled.

### Deploying a canary to Dawnstar

Preflight locally first:

```bash
cd /home/tanmay/projects/nix/nix-homelab-config/nix-homelab-config
nix build .#nixosConfigurations.dawnstar.config.system.build.toplevel --no-link
```

Then deploy from `dawnstar` through deployd, using the checked-out repo path configured on the host:

```bash
homelab-deployd request \
  --action deploy \
  --params '{"flake":"/home/tanmay/nix-homelab-config","host":"dawnstar","timeout":"10m","healthProfiles":["base","router","ingress","vpn","services"]}'
```

Verify before confirming:

```bash
homelab-deployd request --action status
systemctl status extension-<instance-id>-app.service
journalctl -u extension-<instance-id>-app.service -n 100 --no-pager
curl -fsS http://127.0.0.1:<canary-port>/health
curl -kfsS https://<canary-hostname>/health
```

If healthy, confirm:

```bash
homelab-deployd request \
  --action confirm \
  --params '{"deploymentId":"<deployment-id>"}'
```

If unhealthy, do not confirm. Let deployd roll back, or request rollback explicitly:

```bash
homelab-deployd request \
  --action rollback \
  --params '{"deploymentId":"<deployment-id>"}'
```

Avoid plain `nixos-rebuild switch` for managed migrations because it bypasses deployd candidate/rollback semantics.

### Secret flow on Dawnstar

For canaries with pending secrets:

1. Deploy the canary with `ConditionPathExists` guarding the service.
2. Confirm the deploy if the host is otherwise healthy and the service is intentionally pending.
3. Use the control-plane secret inventory to verify the request appears as pending.
4. Fulfill via the write-only secret path.
5. The control-plane should restart only the allowlisted `restartUnits` for that secret.
6. Verify the service starts and consumes the credential from `$CREDENTIALS_DIRECTORY/<logicalName>`.

For long-lived production secrets, prefer moving the fulfilled value into the trusted SOPS/provisioning path once the runtime write-only flow has proven the migration. AI should still see only metadata.

### Cutover from canary to production hostname

Once the canary runs correctly on `dawnstar`:

1. Stop changing the old service; take a backup/snapshot of its state.
2. If needed, import/copy old state into the extension state directory.
3. Change the extension IR publish request from canary hostname to the production hostname.
4. Change the extension listen port to the production port only if necessary; otherwise keep the safer generated port and let nginx/proxy map the hostname.
5. Disable the old hand-written service in `homelab/ai-managed-module.nix` in the same commit that enables the extension production hostname.
6. Deploy through deployd with the `services` health profile.
7. Verify production URL, systemd unit, logs, secret inventory, service registry, and backup manifest.
8. Confirm deployd.
9. In a follow-up cleanup commit, remove obsolete old-service config after one stable deployment window.

### Recommended first Dawnstar services

1. **`nfc-music-proxy` canary**
   - Good first real service because the prototype already covers service, state, publish, secret, health, and backup metadata.
   - Start with `nfc-player-canary.mundus.in` and a non-conflicting port.
   - Verify ESP32/direct LAN behavior separately before production cutover.

2. **`wellness` canary**
   - Good second migration.
   - Decide whether PostgreSQL remains core-owned for the first production migration.
   - Use canary hostname and isolated state until database/state migration is explicit.

3. **Radarr actions before Radarr service migration**
   - Keep the current Radarr service running.
   - Add trusted actions against the existing service using internal API-key injection.
   - Migrate the service itself only after action runner policy, media paths, and backup semantics are proven.

### Dawnstar migration acceptance checklist

A service is considered actually migrated on `dawnstar` only when:

- generated systemd unit is active or intentionally pending on secrets
- production hostname resolves and proxies correctly
- service registry entry is correct
- health check metadata exists and passes
- backup manifest contains the generated item
- secret inventory shows only redacted metadata to AI
- write-only secret fulfillment starts/restarts only allowlisted units
- deployd deployment is confirmed after health verification
- old hand-written service config is removed or explicitly marked legacy

---

## Commit and rollout policy

For each migration slice:

1. Make the smallest useful change.
2. Test with running `~/projects/nix/test-vm` using `switch-to-configuration test`.
3. Run relevant NixOS checks before commit.
4. Commit with a clear message.
5. Use deployd for real host deployment only after VM/test-vm behavior is clean.
6. Keep unrelated worktree artifacts out of commits.

---

## Near-term next slices

Recommended next implementation order:

1. Trusted service action registry schema/prototype.
2. First action proof using `media.nfc-music-proxy.list_tags` and `media.nfc-music-proxy.bind_tag`, because the service path is already VM-tested.
3. Radarr fake-server action proof for `search_movie` and `request_movie`.
4. Real wellness migration plan/pack skeleton.
5. Real nfc-music-proxy migration pack skeleton.
6. Media stack action tooling before media stack service migration.
