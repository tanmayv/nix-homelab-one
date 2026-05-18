# Homelab V1 Architecture

## Status

Draft v1 architecture for the LAN/VPN-first homelab platform.

This document captures the current design direction for:
- protected core services on `dawnstar` and `vps`
- approved git-based extension packs and AI-managed extension instances
- MCP-first remote AI interaction without SSH access to managed hosts
- host-local candidate deploy + strong auto-rollback
- operator-controlled secret fulfillment with no plaintext secret access for AI

See [Documentation map](./README.md) for current vs deprecated/historical docs.

---

## Goals

Build a homelab platform where:
- the operator can manage the system from LAN or VPN
- AI agents can run on another trusted host
- AI can inspect state, propose/configure extensions, request deploys, and debug failures
- AI cannot SSH into managed hosts
- AI cannot directly edit protected core config on managed hosts
- AI cannot read plaintext secrets
- all managed deploys use candidate-first activation with host-local rollback

---

## Non-goals for v1

- public internet exposure for the AI/control API
- general Home Manager extensionability
- untrusted third-party extension marketplace support
- arbitrary shell/systemctl/journalctl/file access for AI
- AI approval of extension source registry entries or secret values
- replacing deployd with MCP or the control plane

---

## Assumptions

### Topology
- `dawnstar` is the private homelab/router node
- `vps` is the public edge and WireGuard hub
- remote operator/AI access happens via WireGuard VPN
- the AI/MCP remote control surface is VPN-only in v1
- operator-local host or LAN access may still exist for trusted UI/CLI workflows, but remote API exposure is VPN-only

### Existing exposure model
The current model remains foundational:
- `access = "lan" | "lan+vpn" | "public"`
- `dawnstar` owns LAN/private ingress and reverse proxying
- `vps` owns public edge forwarding and public DNS concerns

### Deployment safety
- all managed deploys go through `homelab-deployd`
- direct `nixos-rebuild switch` is outside managed safety semantics and should be treated as unsupported for normal operations

---

## Design principles

1. **Core stays protected**
   - networking, ingress, deploy/rollback, secrets, and management substrate stay root-owned and core-controlled

2. **AI manages instances, not the platform**
   - AI works through typed config, proposals, deploy requests, and structured observability

3. **Extension sources are approved, not arbitrary**
   - new git-based extension sources require operator approval before use

4. **MCP is the external AI interface**
   - MCP is the AI-facing contract, but internal control-plane APIs remain the canonical backend

5. **Rollback is host-local and independent**
   - rollback must work even if deployd crashes, the candidate config breaks networking, or the remote broker disappears

6. **Secrets are write-only to operators and runtime-only to services**
   - AI may create logical secret requests, but not read or fulfill values

---

## Trust tiers

## 1. Core platform

Trusted, protected, root-owned.

Owns:
- router / LAN / WAN / NAT / nftables
- WireGuard topology and keys
- dnsmasq / LAN DNS
- nginx / ACME / ingress base config
- service publication registry and policy
- deployd / rollback helper / health framework
- secret backend / materialization / fulfillment UI+CLI
- backup framework and capability brokers
- control-plane API and observability broker
- MCP broker endpoint on `vps`
- approved extension source registry
- audit logs and token issuance

## 2. Approved integration packs

Operator-approved, pinned git sources.

Characteristics:
- mostly first-party or operator-controlled repos in v1
- treated as **semi-trusted**, not sandboxed
- may contain Nix/service-specific logic
- AI may propose a new source or version bump
- operator approval is required before use

Operator approval here is a supply-chain/process boundary, not a security sandbox.

These are **not** arbitrary trusted core plugins by default.
They must stay within the bounded pack lane described below.

## 3. Trusted platform plugins

Separate lane for cases that truly need broad NixOS/Home Manager module power.

Characteristics:
- core-equivalent trust
- operator-installed and reviewed like protected platform changes
- not normal AI-manageable extensions
- not presented as a sandboxed extension lane

## 4. Extension instances

Typed instance data selecting an approved integration pack.

AI-manageable in v1.

Examples of AI-managed instance data:
- enable/disable instance
- typed settings for the pack
- publication request
- logical secret requests
- capability requests
- backup/health metadata within allowed schema

---

## Core vs extension classification

## Always core/platform
- router / firewall / WireGuard / DNS / Cloudflare edge logic
- reverse proxy engine and publication model
- deployd / rollback / health / remote observability broker
- secret backend and secret fulfillment UI/CLI
- SSH/users/auth base
- PostgreSQL capability broker
- MQTT capability broker
- NAS/storage grants capability broker
- backup framework

## Core/protected first-party services in v1
- Home Assistant
- control-plane / management UI/API
- HA/status/management pages used for operations
- `wg-onboard` if used as VPN onboarding/control path

## Likely extension candidates
- wellness app
- `nfc-music-proxy`
- Forgejo
- media stack components (`Radarr`, `Lidarr`, `Prowlarr`, `NZBGet`, `slskd`, `Music Assistant`) once the model is proven
- optional dashboards and app UIs not required for management or recovery

## First migration candidates
Recommended first candidates to prove the model:
1. `wellness`
2. `nfc-music-proxy`
3. `pi remote web UI` if it is not management-critical
4. `Forgejo`
5. one media component later, not the full stack at once

## Near-term operator milestone
Work toward a v1 operator flow where these can run in the new approved-pack/instance model:
- Forgejo
- wellness
- music server components
- Music Assistant

Target operator experience:
1. approve or update the extension instance config in git
2. deploy through `homelab-deployd`
3. open the control-plane web UI
4. see which logical secrets are required for each instance
5. set or update those secret values through the web UI without SSHing into the host

This implies the platform must know, before deployment is considered healthy:
- which secrets a pack declares
- which concrete secret ids an instance binds to those logical secrets
- which units should restart after a secret is fulfilled
- which instances are still pending secret fulfillment

---

## Home Assistant in v1

Home Assistant is core/protected in v1.

Implications:
- base HA service/package/config remain core-owned
- HA health may be rollback-relevant if marked required for this homelab role
- HA appears in inventory as `kind = core-service`
- MCP may expose **read-only** HA observability in v1:
  - integration inventory
  - integration status
  - selected bounded/redacted logs
- HA observability should default to integration/status summary, not broad entity-state dumps
- if entity summaries are added later, they should be behind separate privacy-sensitive scopes because HA data may reveal occupancy, devices, routines, or cameras

Deferred beyond v1:
- general write-capable HA integration/config extension lane
- arbitrary HA YAML fragments
- arbitrary HA service calls from AI
- general Home Manager support

A narrow future lane for HA integration attachments may be added later, but only through typed core-controlled rendering.

---

## Extension model

## Approved source registry

Core-owned registry of approved extension sources.

Each source entry should include at least:
- source id
- git URL
- pinned revision
- hash / provenance metadata
- risk classification
- approval state
- available pack definitions

Policy:
- AI may propose a new source or version bump
- proposed entries remain pending until operator approval
- AI may use only already-approved revisions

## Pack shape

Each approved pack should define typed metadata such as:
- pack id
- version / apiVersion
- settings schema
- capability requests
- logical secret schema
- runtime/service shape
- state/backup metadata
- health model
- publication defaults

In v1, approved packs are intended to cover:
- generic app lane
- bounded NixOS service integration lane

Publication defaults may be suggested by a pack, but public exposure must not happen silently from pack defaults alone. Public exposure should require explicit operator policy or approval.

## Bounded pack renderer and Extension IR

Approved packs in the bounded lanes do not render host configuration directly.
A pack renderer may translate typed instance settings into a normalized **Extension IR**.
Core validates this IR against a closed schema and is the only component that lowers it into final NixOS configuration.

The Extension IR may contain constrained requests for:
- runtime command/package/image
- generated config files under core-chosen paths
- state/cache/data directories by logical name
- logical secret handles
- capability grants
- health checks from approved shapes
- publication requests using `lan | lan+vpn | public`
- backup metadata

The Extension IR must not contain:
- arbitrary NixOS/Home Manager module fragments
- raw option fragments
- raw systemd/nginx/firewall config
- activation scripts
- arbitrary users/groups
- arbitrary secret paths/owners/modes
- arbitrary bind mounts
- arbitrary host file writes

If a pack needs those powers, it must be promoted to the **Trusted Platform Plugin** lane.

Runtime isolation for bounded packs still comes from core-lowered service/container sandboxing, per-instance identities, capability brokers, and secret materialization policy.

## Bounded NixOS service integration lane

This lane exists for services that need more service-specific structure than the generic app lane but still must remain bounded.

Characteristics:
- approved/pinned pack code may evaluate typed settings
- the renderer output is still Extension IR only
- the pack may express service-specific schemas, capability needs, and health/publication defaults
- the pack may not emit arbitrary NixOS/Home Manager config

This is the preferred lane for introducing new service integrations in v1.
If a service cannot fit this lane, classify it as a Trusted Platform Plugin instead of weakening the boundary.

## Generic app lane

Included in v1.

Purpose:
- support low-complexity services without creating a custom integration for every app
- prove the common lowering path early

Constrained capabilities:
- package/image/command
- service runtime config
- state dirs
- logical secret requests
- healthcheck
- publish request
- backup metadata

Not allowed in v1 generic lane:
- raw systemd snippets
- raw nginx snippets
- arbitrary firewall rules
- arbitrary users/groups
- arbitrary secret paths

## Instance config source of truth

Enabled instances should live in a separate typed config file or directory in the repo, loaded by core.

Rationale:
- keeps Git-based audit and reviewability
- avoids stuffing instance data directly into protected host modules
- gives the control plane a structured file it can edit/propose changes to

---

## Secret model

## Secret classes

### Platform secrets
Examples:
- WireGuard keys
- Cloudflare credentials
- control-plane bootstrap credentials
- host SSH/recovery-related secrets

Core-only.

### Extension secrets
Logical request metadata only.

AI may create requests containing:
- logical name
- owning instance/service
- purpose
- required/optional
- rotation hint

AI may not choose:
- materialization path
- owner/group/mode
- secret backend layout
- plaintext value

Core decides materialization paths and runtime exposure.

### AI/control tokens
- short-lived
- revocable
- capability-scoped
- issued by the control plane

Long-lived credentials, if any, are operator-only bootstrap credentials used to mint scoped tokens.

## Fulfillment

Secret fulfillment should support both:
- trusted CLI
- core-owned control-plane UI/API

Both paths must have the same semantics:
- write-only submission
- no plaintext readback
- audit trail
- validation of logical request ids
- core-controlled materialization

---

## Service inventory and topology model

Inventory should model **both** deployed instances and published endpoints.

## Instance inventory
Each instance/service record should include at least:
- stable service id / instance id
- display name
- kind: `core | capability | extension | app`
- source pack id + version or core owner
- target host(s)
- lifecycle state
- health class
- required / rollback-relevant flags
- capability deps by logical name
- secret metadata status
- state/backup summary

## Endpoint inventory
Each endpoint/publication record should include at least:
- linked service/instance id
- hostname / route
- access: `lan | lan+vpn | public`
- owner/edge location (`dawnstar`, `vps`, Cloudflare involvement)
- high-level TLS/public DNS status

The model must support reasoning in both directions:
- app -> runtime -> publication
- hostname -> publication -> owning service

---

## Access control model

## Network boundary
The AI/control API is **VPN-only** in v1.

Normal AI path:
- AI connects only to `vps` over VPN
- `vps` brokers and aggregates structured state/actions
- `dawnstar` exposes only host-local/WG-restricted APIs to the broker

## Identity and authorization
Do not rely on VPN alone.

Required layers:
1. VPN network path
2. control-plane-issued short-lived token
3. capability scopes

### Example scopes
- `inventory:read`
- `topology:read:summary`
- `topology:read:internal`
- `logs:read:extension`
- `logs:read:core`
- `deploy:read`
- `deploy:request`
- `deploy:confirm`
- `rollback:request`
- `config:write:core`
- `extensions:read`
- `extensions:propose`
- `instances:read`
- `instances:propose`
- `instances:write:typed`
- `secrets:request`
- `secrets:status`
- `ha:read:integrations`

Approval scopes remain operator-only:
- approve extension source/revision
- fulfill secret values
- core/trusted plugin changes

---

## Control-plane and MCP layering

## Placement
Primary v1 placement:
- host-local control/deploy/observability APIs on each managed host
- `vps` acts as the external broker/aggregator
- MCP endpoint is hosted on `vps`

## Layering
Recommended stack:

```text
External AI client
  -> MCP server on VPS
  -> auth / scope / audit / redaction layer
  -> internal control-plane APIs
  -> host-local deployd + observability APIs on dawnstar/vps
```

Boundaries:
- MCP = AI-facing tool facade and workflow surface
- internal control-plane API = canonical typed operations and policy decisions
- deployd = host-local deployment/rollback authority
- secret service = metadata + fulfillment policy, no plaintext to AI
- repo/workspace service = controlled Git/config edits and validation

## Why MCP-first externally but not internally
MCP should be the primary external AI contract for interoperability and skills.

But MCP should not own:
- deploy policy
- rollback semantics
- secret policy
- approval logic
- inventory truth

Those belong in the control plane.

---

## Trusted service action tools

Some useful AI workflows require existing service tokens: for example asking an agent to search or request a movie in Radarr, bind an NFC tag, or trigger a bounded Music Assistant operation. The v1 architecture should support these workflows without allowing the AI to read raw secrets, use SSH, or run arbitrary shell commands.

The recommended pattern is a **trusted service action** lane:

```text
AI intent
  -> MCP tool / control-plane action API
  -> trusted action runner
  -> service API call using internal credentials
  -> sanitized structured result back to AI/user
```

Trusted actions are not extension deployment packs. They are bounded operational tools for already-installed services. Each action should declare:
- action id, for example `media.radarr.request_movie`
- owning service/app instance
- strict input schema and output schema
- required secret refs, supplied to the runner as systemd credentials or equivalent trusted runtime materialization
- allowed upstream API endpoints and HTTP methods
- required auth scope, for example `media:write:radarr`
- confirmation policy for side effects
- audit fields to record, excluding secret values

AI may invoke the action, but must not receive the token. The action runner reads the token internally from a trusted path such as:

```text
$CREDENTIALS_DIRECTORY/radarr-api-key
/run/secrets/radarr-api-key
```

and returns only a redacted response such as:

```json
{
  "ok": true,
  "movie": "Arrival",
  "radarrId": 123,
  "status": "queued"
}
```

It must never return:
- API keys or tokens
- raw secret file contents
- broad upstream responses containing sensitive headers
- arbitrary filesystem paths unless explicitly part of a safe schema

## Per-service tool packs

For each service that should expose helpful AI operations, define a small tool pack next to or referenced by the service/extension metadata. Examples:

| Service | Example tools | Secret used internally | Typical policy |
| --- | --- | --- | --- |
| Radarr | `search_movie`, `request_movie`, `get_queue` | Radarr API key | request/download may need confirmation or quota policy |
| Sonarr | `search_series`, `request_episode`, `get_queue` | Sonarr API key | side effects audited |
| Music Assistant | `search_library`, `play_on_player` | MA token | playback may be allowed on selected players |
| `nfc-music-proxy` | `bind_tag`, `list_tags`, `delete_tag` | proxy token | delete requires confirmation |
| Home Assistant | read-only integration/status tools in v1 | HA token if needed | no arbitrary service calls in v1 |

Tool packs should be typed and allowlisted. They may be implemented as:
- a control-plane internal Python action module
- a small packaged CLI invoked by a control-plane action runner
- a systemd transient or oneshot service with `LoadCredential`

For production, prefer long-lived control-plane action handlers for low-latency read operations and short-lived oneshot runners for sensitive write operations. In both cases, secrets are injected by the platform and are not visible to the AI.

## Action scopes, confirmation, and audit

Actions require scopes separate from inventory/deploy/secrets. Suggested scope shape:
- `actions:read:<service>` for safe read-only tools
- `actions:write:<service>` for bounded side effects
- narrower service-specific scopes when useful, e.g. `media:request:radarr`

Side effects should be classified:
- **Auto-allowed within policy:** low-risk reads, queue/status, idempotent tag list operations
- **Allowed with bounded policy:** request a movie if quality/root folder/profile are allowlisted
- **Human confirmation required:** deletes, public exposure, destructive data changes, purchases/subscriptions, broad Home Assistant control

Every action call should be audited with:
- actor/tool token identity
- action id
- sanitized input arguments
- target service/app instance
- result status and upstream object ids
- timestamp and request id

Audit logs must not include secret values.

## Radarr example

User request:

```text
Download Arrival (2016)
```

AI workflow:
1. call `media.radarr.search_movie` with title/year
2. present the selected match if confidence or policy requires confirmation
3. call `media.radarr.request_movie` with the chosen Radarr id, quality profile, and allowlisted root folder
4. report queue/status back to the user

The AI never gets the Radarr API key. The trusted action runner reads it from a credential, calls Radarr, and returns a bounded result.

This model lets the current helpful dawnstar agent behavior continue, but through typed tools rather than broad secret access. Existing direct secret-readable workflows should be migrated into trusted actions before removing direct agent secret access.

See also:
- [Service migration plan](./service-migration-plan.md) for the ordered migration backlog, sample Extension IRs, and per-service trusted action tool contracts.

---

## MCP v1 capability set

## Inventory / topology
- `inventory.list_hosts`
- `inventory.list_services`
- `inventory.get_service`
- `inventory.list_endpoints`
- `inventory.get_topology_summary`

## Deploy / health / rollback
- `deploy.get_status`
- `deploy.get_history`
- `deploy.get_health`
- `deploy.get_rollback_reason`
- `deploy.request`
- `deploy.confirm`
- `deploy.rollback`

## Logs
- `logs.get_service_logs`
- `logs.get_deploy_logs`

## Extensions
- `extensions.list_approved_sources`
- `extensions.list_packs`
- `extensions.get_pack_schema`
- `extensions.propose_source`
- `extensions.propose_version_bump`
- `extensions.list_pending_approvals`

## Instances
- `instances.list`
- `instances.get`
- `instances.propose_create_or_update`
- `instances.propose_disable`

## Repo / validation
- `repo.get_diff`
- `repo.validate`
- `repo.prepare_revision`

## Secrets metadata
- `secrets.list_requests`
- `secrets.create_request`
- `secrets.get_status`
- `secrets.list_pending`

## Trusted service actions
- `actions.list_available`
- `actions.get_schema`
- `actions.invoke`
- service-specific aliases such as `media.radarr.search_movie` may be exposed by MCP, but should map back to the same control-plane action registry and scopes

## Home Assistant read-only
- `ha.list_integrations`
- `ha.get_integration_status`
- future optional `ha.get_entity_summary` should be separate and privacy-sensitive

Not in v1:
- shell access
- arbitrary file read/write
- raw journal access
- direct service restarts
- AI secret fulfillment or readback
- direct HA service/device control

---

## Agent skills

V1 should support high-level skills on top of the bounded MCP tools.

Examples:
- `add_extension_instance`
- `update_extension_instance`
- `propose_extension_source`
- `request_secret_for_service`
- `validate_and_deploy`
- `debug_failed_deploy`
- `inspect_service_exposure`
- `inspect_home_assistant_integrations`
- `request_movie_download` through a trusted Radarr action, not by reading the Radarr token
- `bind_nfc_tag` through a trusted `nfc-music-proxy` action

Skills are workflow glue, not a privilege boundary.
They must not bypass:
- approval workflows
- deployd lifecycle
- secret policy
- rollback semantics

---

## Observability and logs

## Default observability detail
Default AI tokens should get **moderate detail**:
- logical service topology
- host roles
- exposure class
- health summaries
- logical endpoints

Raw internal details such as IPs, unit names, and upstream addresses should require elevated scope.

## Logs policy
- only allowlisted service/core logs
- bounded by line/byte/time window
- redacted server-side
- audited per read
- mapped by logical service/log class, not arbitrary unit names
- requests for arbitrary unit names, journal filters, or file paths must be rejected
- responses should include redaction/truncation markers when data is incomplete

AI should get:
- extension logs by default scope
- selected allowlisted core logs under separate scope

---

## Deploy model

All managed deploys go through `homelab-deployd`.

This includes:
- core changes
- capability changes
- extension instance changes

Why:
- candidate-first activation
- rollback arming
- health profiles
- audit trail
- consistent confirmation semantics

## Confirmation policy

Confirmation must never bypass failed local or remote health gates.
Stale deployment IDs must be rejected.

### Extension-only deploys
- local health
- broker/VPN confirmation
- rollback if confirmation never arrives before deadline
- lighter health profile and shorter timeout than core deploys
- broker confirmation may be automatic once expected health and management path checks pass

### Core/network/ingress deploys
- stricter health profile
- longer timeout
- explicit remote confirmation required
- rollback on missed confirmation deadline
- operator policy may require a stricter approval/confirmation path than extension-only deploys

### AI confirm scope
- `deploy:confirm` should be separately scoped from `deploy:request`
- an AI token must not be able to confirm arbitrary deployments
- if AI confirmation is allowed, it should be limited to the active deployment it requested and only after required health gates pass

---

## Strong auto-rollback model

## Core rule
Every managed activation is a candidate until confirmed.

Rollback must be armed **before** switch and must remain independent of the candidate generation.

## Independence requirements
- rollback helper/timer must not depend on the candidate config
- rollback helper and health checker should run from trusted pre-switch store paths, not candidate-generated paths
- deployd should execute activation with timeout/hang protection
- rollback should be armed using a pre-existing or transient systemd timer/service that survives candidate changes to deployd-related units
- previous stable generation must be pinned during candidate window and protected from GC
- rollback payload must be persisted before switch
- stale confirms must be rejected
- reboot/restart reconciliation must not silently promote candidates to stable
- boot/default generation handling must not silently make an unconfirmed candidate the new stable baseline

## Failure handling

### Immediate rollback on substrate failure
Examples:
- deployd state corrupt
- rollback helper/timer missing and unrecoverable
- previous stable generation missing
- sshd disabled or missing
- critical filesystem read-only/full

### Immediate rollback on structural core failures
Examples:
- missing LAN bridge or expected IP
- missing default route
- missing nftables core tables/chains
- dnsmasq/nginx unit hard-failed due config error
- required WireGuard interface absent

### Retry then rollback on convergence failures
Examples:
- service still starting
- nginx listener not ready yet
- WireGuard handshake stale but interface exists
- required mount not ready yet

### App failures
- optional apps do not trigger rollback by default
- apps may trigger rollback if marked `required` or `rollback-relevant`

## Dawnstar rollback-relevant health classes

### Substrate / management
- systemd/dbus basic health
- root/critical filesystems writable and not full
- deployd service/API/socket responsive locally
- rollback helper/timer armed
- deployd state dir readable/writable
- previous stable generation exists and pinned
- sshd active and listening on expected interfaces

### Network-core
- LAN bridge exists, up, expected LAN IP/CIDR present
- upstream interface/IP/default route present
- forwarding/sysctls correct for router role
- nftables core tables/chains and forwarding/NAT rules present
- dnsmasq active and serving expected local query
- WireGuard interface present with expected WG IP
- route/probe to VPS WG IP succeeds when expected

### Ingress-core
- nginx active and config-valid
- expected listeners present
- management/status vhost reachable locally through nginx
- required vhost registry entries rendered
- required TLS files present/readable

### Capability-required
Only when required by host profile or deploy:
- postgres local probe
- mosquitto local probe
- required NAS mount probe

## VPS rollback-relevant health classes

### Substrate / management
- systemd/dbus basic health
- root/critical filesystems writable and not full
- deployd service/API/socket responsive locally
- rollback helper/timer armed
- deployd state dir readable/writable
- previous stable generation exists and pinned
- sshd active and listening on expected interfaces

### Network-core / public edge
- public interface up with expected addressing
- default route present
- nftables edge firewall tables/chains present
- expected edge policy intact
- WireGuard hub interface up with expected IP
- route to dawnstar WG IP exists
- local probe to dawnstar over WG succeeds when appropriate

### Ingress-core
- nginx stream/proxy config valid
- public 80/443 listeners present when expected
- local forwarding probe through public edge path succeeds when appropriate
- remote/public probe required for core ingress deploys

### Cloudflare/DDNS
- deterministic local DNS/public-edge misconfiguration can be rollback-relevant
- transient provider/API failures should usually degrade, not force rollback

---

## Implementation direction for v1

1. keep host-local control/deploy/observability APIs authoritative
2. add/strengthen the VPS broker role for remote AI interaction
3. define typed approved source registry and typed instance config files
4. build the generic app lane first
5. migrate one or two safe extension candidates
6. expose the v1 MCP tool surface from the broker
7. keep Home Assistant read-only in MCP and core/protected in config
8. preserve strong host-local rollback semantics throughout

---

## Open items after this document

Implementation tracking snapshot:
- [x] single-VM deployd smoke and rollback canaries
- [x] initial control-plane scoped auth for read + write control-plane endpoints
- [ ] production token provisioning model and authenticated dashboard exposure
- [x] initial machine-readable schemas for source registry, instance config, pack metadata, and Extension IR
- [x] fast schema validation over sample fixtures
- [x] cross-file schema and contract validation over sample registry, instance, pack, and IR fixtures
- [x] initial authoritative repo paths and validation for source registry + instances
- [ ] authoritative repo data validation for registry, instances, packs, and IR
- [ ] exact inventory and deployment JSON contracts
- [x] trusted service action registry/schema for per-service tools that can use secrets internally without exposing them to AI
- [x] trusted `nfc-music-proxy` action runner/registry-consumer prototype in a VM
- [x] fake-Radarr trusted `search_movie` action prototype in a VM
- [ ] MCP tool schemas and auth scopes
- [x] concrete repo paths for instance config and approved source registry
- [x] minimal generic-app lowerer prototype behind a VM test
- [x] authoritative-data-driven generic-app lowering prototype in a VM
- [x] prototype stateDirs lowering in a VM
- [x] prototype LAN publishRequests lowering into homelab.services/service-registry in a VM
- [x] prototype secretRefs metadata-only lowering into AI secret request inventory in a VM
- [x] control-plane read-only secret inventory API/dashboard slice
- [x] control-plane write-only secret fulfillment API/dashboard prototype slice
- [x] reduced/redacted AI-facing secret inventory shape + dashboard escaping follow-up
- [x] durable fulfillment refresh semantics across control-plane restart in the VM fixture (per-secret runtime path when available; file fallback otherwise)
- [x] prototype runtime secret consumption lowering for one extension service in a VM (systemd credentials from logical secret refs)
- [x] first real extension migration prototype (`wellness`) end to end in a VM (secret request inventory -> control-plane fulfillment -> runtime secret consumption -> service starts)
- [x] safe identifier/path validation for secret logical names and resolved secret ids in schemas + prototype lowering
- [x] pending-secret service activation semantics for prototype services (skip before fulfillment; start/restart declared units after fulfillment)
- [x] second extension migration prototype (`nfc-music-proxy`-shaped, using the real proxy app code) end to end in a VM
- [x] prototype operational metadata lowering for `nfc-music-proxy`-shaped extensions (LAN publish, health metadata, backup inventory) in a VM
- [x] first two extension migration prototypes (`wellness`, `nfc-music-proxy`)

Likely next implementation/design tasks:
- extend authoritative repo data validation beyond source registry + instances to packs and IR
- validate authoritative repo data files against the registry, instance, pack metadata, and Extension IR contracts
- start converging prototype health metadata with deployd healthcheck inputs
- define exact inventory and deployment JSON contracts
- prototype fake-Radarr trusted `request_movie` with allowlisted policy metadata and confirmation handling
- define MCP tool schemas and auth scopes
- decide concrete repo paths for instance config and approved source registry
- decide whether `pi remote web UI` is extension-candidate or management-critical
- prototype first two extension migrations (`wellness`, `nfc-music-proxy`)
- update docs and policy scripts to reflect the new control boundary
