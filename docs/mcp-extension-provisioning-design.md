# MCP extension provisioning and deploy design

## Status

Design-only proposal.

- no implementation in this slice
- no deploy/restart/build in this slice
- intended to follow the current read-only MCP and control-plane foundations

---

## Goal

Design a safe way for AI and remote operators to use MCP to:

- request new homelab apps/services/extensions
- propose typed instance configuration for approved packs
- validate requests against schemas/policy
- request candidate deploys through the existing control plane and `homelab-deployd`
- observe deploy/secret/approval state
- confirm or rollback candidates with explicit human approval

without granting:

- SSH/root/shell access
- arbitrary file editing
- arbitrary Nix mutation
- direct deployd socket access
- plaintext secret access
- direct mutation of protected `homelab.core.*` internals

This design must preserve the current platform direction:

- `homelab.core.*` remains protected
- extension/app requests go through bounded `homelab.extension.*` or constrained `homelab.userManaged.*` overlays
- approved extension metadata and prototype lowering remain the preferred app path
- `homelab-deployd` remains the deploy authority
- VM/test-first and candidate/confirm/rollback remain mandatory

---

## Non-goals

This design does **not** propose:

- replacing the current read-only MCP facade
- exposing deployd's Unix socket to MCP clients
- letting MCP write arbitrary Nix files
- letting AI add arbitrary source URLs directly to the trusted source registry
- letting AI read, echo, or transport plaintext secret values
- letting AI remove legacy handwritten services automatically during first canary rollout
- permitting more than one real extension canary at a time
- broad write access to protected networking, ingress, firewall, VPN, DNS, or secret materialization internals

---

## Problem statement

Today the MCP facade is intentionally read-only and LAN/VPN-only. That is correct for current risk.

The next product step is not “make MCP able to edit anything.”

The next product step is:

1. keep the current read-only MCP surface intact
2. introduce a bounded request/proposal layer for extension instances
3. route any deploy operation through the control plane and `homelab-deployd`
4. require explicit human approval before remote AI-triggered writes/deploys
5. keep source trust, secret fulfillment, and rollback policy core-owned

---

## Threat model

### Threats to defend against

1. **Over-broad host power**
   - AI obtains shell/SSH/root or arbitrary systemd/journalctl access

2. **Protected config mutation**
   - AI directly edits router/firewall/DNS/proxy/secrets/deployd internals

3. **Supply-chain expansion without review**
   - AI points the system at an arbitrary git repo/revision

4. **Secret disclosure**
   - AI sees plaintext secret values, runtime paths, tokens, or raw secret files

5. **Unsafe deploy requests**
   - AI bypasses candidate-first deploy or confirm gates

6. **Replay/confused deputy issues**
   - a read-only token is reused for writes
   - a deploy request is replayed without fresh approval

7. **Silent cleanup/cutover**
   - AI removes legacy handwritten services before canary success is proven

8. **Audit gaps**
   - the operator cannot tell who requested what and what was actually deployed

### Trust assumptions

- Dawnstar and the control plane remain trusted core-owned substrates
- approved packs/sources are semi-trusted and operator-pinned
- remote AI agents are useful but must remain policy-constrained
- the human operator is the approval authority for remote write/deploy actions

---

## Design principles

1. **Keep read-only MCP read-only**
   - do not weaken the existing published read-only facade by default

2. **Typed requests, not arbitrary edits**
   - MCP submits bounded request objects, not file patches or shell commands

3. **Control plane owns write policy**
   - write validation, approval state, audit, and deploy integration stay in the control plane

4. **Deployd remains the only deploy authority**
   - deploy requests still become `control-plane -> deployd`, not `MCP -> socket`

5. **Human approval for remote writes**
   - remote AI-triggered write/deploy actions require explicit operator confirmation

6. **Secrets stay metadata-only to AI**
   - AI can request logical secrets and see pending/present state, but not values or secret paths

7. **One real canary at a time**
   - the control path must enforce or at least strongly gate single-canary host rollout

8. **Cleanup is separate and explicit**
   - removing legacy handwritten services must be a distinct approved step after canary proof

---

## Recommended architecture

## Summary

Recommended path:

- keep the existing `homelab-mcp-readonly` facade unchanged for read-only observability
- add a **new control-plane write/request API layer** for extension/app provisioning
- optionally add a **separate write-scoped MCP facade** later as a thin adapter over that write API
- do **not** expand the currently published read-only MCP endpoint into a mixed read/write surface

### Proposed layering

```text
AI client
  -> read-only MCP facade (existing)
  -> operator/write MCP facade (future, separate)
  -> control-plane write/request API
  -> repo request artifacts + validation + approval state
  -> control-plane deploy bridge
  -> homelab-deployd
```

### Why this is recommended

This keeps three boundaries clean:

1. **read-only observability** remains usable and low-risk
2. **write/proposal policy** remains control-plane-owned and typed
3. **deployment authority** remains inside deployd

---

## Alternative comparison

## Option A — expand the existing MCP facade with write scopes

### Pros
- one endpoint and one transport
- fewer processes/services
- simpler client discovery

### Cons
- increases blast radius of a mistake in the current MCP service
- makes token/scope separation easier to get wrong
- risks scope confusion between read-only and mutating tools
- couples current published read-only endpoint to immature write flows
- makes conservative rollout harder

## Option B — keep read-only MCP separate and add a privileged broker/write facade

### Pros
- preserves current read-only behavior and auth story
- easier to keep unpublished/local-only until proven
- easier to give separate credentials, rate limits, approval semantics, and audit treatment
- simpler mental model: one MCP for observability, one for operator-approved mutations

### Cons
- more components
- more configuration/auth plumbing
- clients may need to know two MCP capabilities/endpoints

## Recommended decision

Choose **Option B**.

More specifically:

1. **first** build the control-plane write/request API and approval model
2. **then** expose that API through a separate write-scoped MCP facade if still useful
3. keep the current published read-only MCP facade unchanged except for additional read-only tools

This gives a safer product path than turning the current published MCP endpoint into a mixed control surface.

---

## Capability boundaries

## Protected/core-owned

These remain outside direct MCP write scope:

- `homelab.core.network.*`
- `homelab.core.ingress.*`
- `homelab.core.secrets.materialization`
- `homelab.core.secrets.requests|pending|inventory` ownership rules
- `homelab.core.deployd`
- `homelab.core.controlPlane`
- base Home Assistant/NAS/router/firewall/VPN/backups internals
- deployd socket path and raw request transport

## MCP-write-eligible surfaces

Only bounded request surfaces should be writable:

- approved extension instance requests
- instance enable/disable intent
- canary target selection within an explicit single-canary policy
- logical secret bindings/metadata requests
- deploy request intents
- confirm/rollback requests with explicit approval tokens

## Suggested new bounded config lanes

### 1. Extension instance request lane

A structured lane for AI/operator-requested app instances, conceptually under one of:

- `homelab.extension.instances.*`
- or a constrained `homelab.userManaged.<host>.extensions.*` overlay

This lane should carry typed intent such as:

- `pack`
- `sourceId`
- `revision`
- `settings`
- `publishRequest`
- `secretBindings`
- `targetHost`
- `canary = true|false`

### 2. Canary selection lane

A constrained host-local overlay to say which single reviewed canary is active, instead of letting AI edit `hosts/dawnstar/migrations/extensions-canary.nix` directly.

Conceptually:

```nix
homelab.userManaged.dawnstar.extensions = {
  activeCanary = "wellness-canary";
  allowLegacyParallel = true;
};
```

### 3. Approval/deploy request lane

Separate control-plane state for:

- pending proposal
- approved-for-commit
- approved-for-deploy
- deployed candidate
- confirmed stable
- rolled back

This should be control-plane state, not inferred only from chat history.

---

## Source trust and pinning model

## Sources and packs

The current approved source model remains authoritative:

- `extensions/sources.json`
- `extensions/packs/*/metadata.json`
- pinned revision/provenance fields

## Rules

1. AI may **reference** only already-approved sources/revisions by default
2. proposing a new source URL or revision is a separate approval workflow
3. instance requests must bind to:
   - approved `sourceId`
   - approved pinned revision
   - approved `pack`
4. pack metadata and schemas are read-only to normal AI provisioning tools

## Separate request types

Treat these as distinct classes:

- **instance request**: safe earlier
- **source registry change request**: later, rarer, higher-risk

---

## Secret model

## Principles

- AI requests secret **metadata**, never values
- services receive secrets at runtime via systemd credentials or existing core secret materialization
- operators fulfill secrets through trusted write-only UI/CLI paths

## Request flow

1. AI creates/updates an instance request with logical secret requirements
2. control plane renders or records pending secret requests
3. MCP read-only can show status only:
   - pending/present
   - logical secret name
   - description
   - requested-by instance/app
4. operator fulfills the secret out-of-band through the control-plane secret UI or a trusted helper
5. service starts/restarts only through approved runtime secret wiring

## What MCP must never return

- plaintext values
- runtime secret file contents
- token/path overrides
- secret ownership/mode internals unless a future operator-only surface explicitly needs them

---

## Deploy integration without exposing the socket

## Rule

MCP must never talk to `/run/homelab-deployd.sock` directly.

## Required path

```text
MCP write facade
  -> control-plane deploy request API
  -> deployd request wrapper
  -> homelab-deployd
```

## Why

- keeps authz/policy centralized in the control plane
- avoids giving MCP raw deployd action reachability
- preserves existing deploy contract tests and candidate semantics

## Deploy request gating

The control plane should reject deploy requests unless:

- request object is schema-valid
- referenced source/pack/revision is approved
- target host is allowlisted
- no conflicting active canary exists
- required approval state exists
- secrets policy is satisfied for the chosen rollout mode
- VM/eval proof status is acceptable for that request class

---

## Human approval gates

Remote AI write flows should require explicit approval at multiple points.

## Gate 1 — source trust

Needed when:
- introducing a new source URL
- bumping to a new source revision not already approved

## Gate 2 — instance proposal approval

Needed before the control plane persists or activates a materially new instance request from a remote AI actor.

Possible modes:
- approve exact request hash
- approve exact diff against previous request

## Gate 3 — deploy approval

Needed before a remote actor can trigger a candidate deploy.

This approval should be fresh and tied to:
- request id
- target host
- repo revision or rendered request hash
- timeout window

## Gate 4 — candidate confirmation

Needed to promote candidate -> stable.

This can be:
- explicit human action in the control plane UI
- or a strongly-scoped operator token flow

## Gate 5 — legacy cleanup

Separate explicit approval after canary success. Never bundle automatic legacy removal into first deploy confirmation.

---

## Proposed control-plane API surfaces

This section is design-level only.

## Read-only resources

### `GET /api/extensions/catalog/sources`
Returns approved source ids and pinned revisions only.

### `GET /api/extensions/catalog/packs`
Returns approved pack ids, versions, schemas, and allowed target hosts/access classes.

### `GET /api/extensions/requests`
Returns request summaries and approval/deploy state.

### `GET /api/extensions/requests/<id>`
Returns full sanitized request details, validation results, and audit history.

### `GET /api/extensions/instances`
Returns currently active/proposed instances and their source/pack linkage.

## Write endpoints

### `POST /api/extensions/requests`
Create or update a typed extension instance request.

Example input:

```json
{
  "requestId": "wellness-canary-01",
  "targetHost": "dawnstar",
  "sourceId": "wellness-pack",
  "revision": "<approved-revision>",
  "pack": "wellness",
  "instanceId": "wellness-canary",
  "mode": "canary",
  "settings": {
    "port": 18081
  },
  "publishRequest": {
    "host": "wellness-canary.mundus.in",
    "access": "lan"
  },
  "secretBindings": {
    "app-env": "wellness-canary-env"
  }
}
```

### `POST /api/extensions/requests/<id>/validate`
Run schema/policy/render checks without deploy.

### `POST /api/extensions/requests/<id>/approve`
Operator-only approval of the typed request.

### `POST /api/extensions/requests/<id>/request-deploy`
Requests candidate deploy through deployd after approval.

### `POST /api/extensions/requests/<id>/confirm`
Confirms the resulting candidate deploy.

### `POST /api/extensions/requests/<id>/rollback`
Requests rollback of the active candidate deployment.

### `POST /api/extensions/requests/<id>/mark-cutover-complete`
Separate post-canary operator action enabling explicit cleanup workflows later.

---

## Proposed MCP tool set

If a separate write-scoped MCP facade is added, keep the initial tool set small.

## Read-only catalog / request tools

### `list_approved_extension_sources`
Returns approved source ids and pinned revisions.

### `list_extension_packs`
Returns approved packs, target hosts, access classes, and schema summaries.

### `get_extension_request`
Returns one request with validation/approval/deploy status.

### `list_extension_requests`
Returns summarized request queue/history.

## Write/proposal tools

### `propose_extension_instance`
Creates or updates a typed request object.

### `validate_extension_instance`
Runs bounded validation and render checks.

### `request_extension_deploy`
Submits a candidate deploy request after approval.

### Deferred until scoped auth/approval policy

`approve_extension_request`, `confirm_extension_deploy`, and `rollback_extension_deploy` are intentionally not exposed by the current unauthenticated `homelab-mcp-extensions` slice. They remain future lifecycle operations that require scoped auth/operator approval design.

## Secret metadata tools

### `list_extension_secret_requirements`
Returns pending/present logical secret requirements for one request.

### `request_secret_fulfillment_notice`
Creates an operator-visible fulfillment task without carrying any secret value.

## Deliberately excluded from v1 write MCP

- arbitrary git commit/push tools
- arbitrary repo file editors
- arbitrary `nixos-rebuild` wrappers
- source-registry mutation by default
- secret fulfillment values
- journald/systemctl shell-like tools

---

## Suggested MCP schemas

## `propose_extension_instance`

```json
{
  "type": "object",
  "properties": {
    "requestId": { "type": "string" },
    "targetHost": { "type": "string", "enum": ["dawnstar", "vps"] },
    "sourceId": { "type": "string" },
    "revision": { "type": "string" },
    "pack": { "type": "string" },
    "instanceId": { "type": "string" },
    "mode": { "type": "string", "enum": ["canary", "primary"] },
    "settings": { "type": "object" },
    "publishRequest": {
      "type": "object",
      "properties": {
        "host": { "type": "string" },
        "access": { "type": "string", "enum": ["lan", "lan+vpn", "public"] }
      },
      "required": ["host", "access"],
      "additionalProperties": false
    },
    "secretBindings": {
      "type": "object",
      "additionalProperties": { "type": "string" }
    }
  },
  "required": ["requestId", "targetHost", "sourceId", "revision", "pack", "instanceId", "mode"],
  "additionalProperties": false
}
```

## `validate_extension_instance`

```json
{
  "type": "object",
  "properties": {
    "requestId": { "type": "string" }
  },
  "required": ["requestId"],
  "additionalProperties": false
}
```

## `request_extension_deploy`

```json
{
  "type": "object",
  "properties": {
    "requestId": { "type": "string" }
  },
  "required": ["requestId"],
  "additionalProperties": false
}
```

---

## Lifecycle: request -> validation -> VM proof -> deploy -> confirm/rollback

## Phase A — request creation

1. AI selects an approved source/revision/pack
2. AI submits a typed instance request
3. control plane stores request state and initial audit entry

## Phase B — validation

Control plane runs bounded checks such as:

- JSON schema validation
- approved source/revision check
- pack existence check
- instance id/host uniqueness checks
- one-canary policy checks
- publish host/access policy checks
- secret binding shape checks
- authoritative lowering/render proof checks where available

Result is stored as structured validation output, not free-form shell output.

## Phase C — VM/eval proof gate

Before real-host deploy eligibility:

- run required Nix checks for that pack/request class
- optionally require a reusable VM proof result
- record which proof set passed and at which repo/request hash

Remote AI can read proof status but should not be able to waive it.

## Phase D — human approval

Operator approves the validated request and optionally approves deploy.

## Phase E — candidate deploy

Control plane calls deployd with:

- approved flake path
- approved target host
- bounded timeout
- approved health profiles

## Phase F — candidate verification

Use existing deployd health and control-plane observability.

For app/extension requests, operator/AI may inspect:

- deployd status/health
- service status/log summaries via existing read-only MCP tools
- pending secret state

## Phase G — confirm or rollback

- candidate is confirmed only after explicit operator approval
- failures or timeout lead to normal deployd rollback
- control plane records final outcome and audit trail

## Phase H — cleanup/cutover

A separate approved follow-up step:

- disable/remove legacy handwritten service definitions only after canary proof
- never combine this with first canary request approval automatically

---

## Policy and allowlist model

## Host policy

Each tool/request must be constrained by allowlisted target hosts.

For early rollout, prefer:

- `dawnstar` only
- no public edge mutation from MCP write tools initially

## Pack policy

Each approved pack may declare:

- allowed target hosts
- allowed rollout modes (`canary`, later `primary`)
- allowed access classes
- whether secrets are required
- whether VM proof is mandatory
- whether public exposure is forbidden in AI-managed mode

## Source policy

- only approved source ids/revisions may be referenced
- source additions/bumps are separate request types and operator-only approvals

## Canary policy

Enforce or strongly gate:

- one real host-local canary at a time
- unique host/port/state dir
- no implicit legacy removal

---

## Logging and audit

Every write/proposal/deploy action should create structured audit records.

Minimum fields:

- timestamp
- actor identity
- auth scope/token id
- MCP tool or control-plane endpoint
- request id / instance id / source id / revision
- previous state -> new state
- approval actor if applicable
- deployd deployment id if applicable
- confirm/rollback result

Suggested storage:

- control-plane state directory
- append-only audit JSON lines
- optionally mirrored into git commit metadata later, but git history alone should not be the only audit source

Audit output must remain sanitized:

- no plaintext secrets
- no secret file contents
- no token values

---

## Failure and rollback behavior

## Validation failure

- request remains pending/invalid
- no deploy request is sent
- structured errors are returned

## Missing secrets

- request may remain blocked waiting for operator fulfillment
- or deploy may proceed only if the pack supports clean pending-secret skip semantics
- never fake secret presence for AI convenience

## Candidate health failure

- normal deployd rollback path applies
- request state records `rolled_back`
- MCP/control-plane expose sanitized reason/status only

## Approval expiry

- deploy approvals should expire and bind to exact request hash/revision
- stale approval cannot be replayed for a changed request

## Partial rollout / legacy coexistence

- canary keeps legacy service running unless explicit cutover approval exists
- cleanup becomes a separate tracked request/action

---

## Tests and checks

A safe implementation should ship with layered proof.

## Eval/schema checks

- request schema validation
- approved source/revision enforcement
- pack/host/access allowlist enforcement
- one-canary policy checks
- no protected core path mutation through request lowering

## Control-plane API contract tests

- auth scope enforcement
- request object validation
- approval state transitions
- sanitized error shapes
- deployd request forwarding contracts

## MCP facade tests

- read-only MCP unchanged
- write MCP tools expose only approved schemas
- no shell/SSH/file-edit tools
- invalid params return safe structured errors
- no token/path leakage in failures

## VM tests

- fake approved pack request -> validation -> deploy request -> awaiting confirmation -> confirm
- rollback on health failure
- pending secret path behavior
- audit entries written as expected

## Real-host preflight requirements

Before any Dawnstar rollout class:

- relevant pack authoritative checks pass
- target host build passes
- deployd/control-plane API contract checks pass
- request-specific VM proof status is green

---

## Phased implementation plan

## Phase 0 — design and contracts

- design doc
- request object schemas
- approval state machine sketch
- no code paths yet

## Phase 1 — control-plane request store and validation only

- local-only write API
- no deploy path yet
- create/update/list/get/validate request objects
- audit and approval state persistence

## Phase 2 — deploy bridge without MCP writes yet

- control-plane `request-deploy/confirm/rollback` for approved request ids
- deployd integration stays behind control plane
- VM proof for request -> candidate -> confirm/rollback

## Phase 3 — separate write-scoped MCP facade

- local-only first
- narrow tool set only
- separate credentials/scopes from read-only MCP
- explicit operator confirmation path

## Phase 4 — minimal safe real-host canary

Recommended first real-host canary for this provisioning path:

- already-approved source and pack only
- LAN-only or LAN+VPN-only host
- no public exposure change unless already policy-approved
- unique canary hostname
- no legacy removal
- ideally no new plaintext secrets required for the first end-to-end request

A good class is a **no-secret bounded helper app** or a **no-secret extension canary equivalent to the current low-risk migration path**, not a high-token media/registry service first.

## Phase 5 — broader pack/source workflows

Only after the above is proven:

- source update requests
- more complex secreted apps
- public exposure requests with additional policy review
- optional Pi/agent UX wrappers over the operator MCP facade

---

## Minimal safe canary recommendation

The first safe product canary for this design should be:

- one approved pack already present in the repo
- a new instance id and hostname
- one host -> one unit mapping
- no raw firewall openings
- no legacy service removal
- explicit operator approval before deploy and before confirm

This proves:

- request object creation
- schema/policy validation
- approval state
- deployd integration
- audit trail
- candidate confirm/rollback behavior

without immediately taking on:

- source-registry mutation
- public ingress changes
- secret-heavy services
- cleanup automation

---

## Recommendation summary

1. **Do not expand the current published read-only MCP facade into a mixed read/write endpoint.**
2. **Build the write/provisioning model first in the control plane as typed request/approval/deploy APIs.**
3. **Expose write capabilities later through a separate write-scoped MCP facade only after the control-plane API is proven.**
4. **Keep deployd, secrets, protected core config, and source trust as control-plane/core-owned boundaries.**
5. **Require explicit human approval for remote AI-triggered writes, deploys, confirms, and cutover cleanup.**
6. **Start with a minimal, no-secret, single-canary, approved-pack flow before broader service onboarding.**
