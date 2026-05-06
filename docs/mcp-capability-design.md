# MCP Capability Design for Remote AI Operations

## Goal

Provide a remote MCP-compatible interface that gives an AI a **fast edit/validate/deploy/observe loop** without running on `dawnstar` and without direct access to protected files or plaintext secrets.

---

## Design principles

1. **Workspace-first**: AI edits a repo workspace, not the host.
2. **Host-local safety**: deploy/rollback still happen through `homelab-deployd` on `dawnstar`.
3. **Least privilege**: AI can only mutate allowed config files.
4. **Structured observability**: AI should read status/logs/health without shelling into the host.
5. **Secret custody stays local/root-owned**.

---

## MCP server split

Recommended design: two MCP-facing capability groups.

### A) Workspace MCP server
Backed by a repo checkout in a safe environment.

Responsibilities:
- read/write allowed files
- show diffs
- run local validation
- inspect pending AI secret requests
- prepare deployable revision

### B) Deployment MCP bridge
Backed by a narrow broker with access to `dawnstar` deploy operations.

Responsibilities:
- request deploy of a validated revision
- fetch deploy status
- fetch healthcheck result
- fetch logs
- confirm or rollback

This avoids giving the AI broad host access.

---

## Capability set

## 1) Workspace capabilities

### `workspace.read_file`
Allowed paths:
- `homelab/ai-managed-module.nix`
- `homelab/ai-secrets.nix`
- selected docs (`docs/**`)
- optionally read-only generated policy docs

### `workspace.write_file`
Allowed paths:
- `homelab/ai-managed-module.nix`
- `homelab/ai-secrets.nix`

Reject writes to:
- `core/**`
- `hosts/**`
- `flake.nix`
- `secrets/**`

### `workspace.diff`
Show current diff in allowed files.

### `workspace.validate`
Runs:
- `nix flake check`
- `scripts/check-ai-boundaries.sh` (recommended future addition)
- optional formatting/lint checks

Returns structured output:
- success/failure
- stderr/stdout excerpts
- failing files/options if known

### `workspace.pending_secrets`
Reads pending secret requests from:
- `homelab/ai-secrets.nix`
- evaluated `homelab.aiSecrets.pending` if available

### `workspace.prepare_revision`
Produces a deployable revision reference:
- git commit SHA
- branch/ref
- or content bundle ID

---

## 2) Deployment capabilities

### `deploy.request`
Inputs:
- revision identifier
- host (`dawnstar`)
- timeout
- health profiles

Behavior:
- broker resolves revision
- invokes `homelab-deployd request --action deploy ...`
- returns deployment ID

### `deploy.status`
Returns:
- deployd state
- stable/candidate generation
- rollback deadline
- last health report
- rollback reason

### `deploy.health`
Returns:
- structured healthcheck payload

### `deploy.logs`
Returns filtered logs for:
- `homelab-deployd.service`
- selected AI-managed service units
- last deployment journal window

### `deploy.confirm`
Confirms a candidate deployment.

### `deploy.rollback`
Requests manual rollback.

### `deploy.records`
Reads deployment record JSON/history.

---

## Fast feedback loop design

The key is to avoid round-tripping through raw SSH and shell for every step.

## Preferred AI loop

1. `workspace.read_file`
2. `workspace.write_file`
3. `workspace.validate`
4. `workspace.diff`
5. `workspace.prepare_revision`
6. `deploy.request`
7. poll `deploy.status`
8. read `deploy.logs`
9. if healthy, `deploy.confirm`
10. otherwise inspect rollback and iterate

This is the minimal remote-first loop.

---

## Broker design

The deployment MCP bridge should not run arbitrary commands from the AI.

Instead it should expose only fixed operations.

### Broker responsibilities
- fetch approved revision
- stage revision locally for deploy
- run deployd action
- collect structured status/logs
- enforce host allowlist (`dawnstar`, maybe `vps` later)

### Broker can be implemented as
- SSH wrapper script
- small HTTP API
- MCP tool backed by SSH internally
- CI runner job dispatcher

### Recommendation
Start with a **thin SSH-backed broker**, then upgrade later.

---

## Revision handling

### Best option
Deploy pinned git revisions.

Broker flow:
1. clone/fetch repo on host-side staging area or trusted runner
2. checkout requested SHA
3. call deployd with that path
4. record SHA in deployment metadata

This gives reproducibility and auditing.

---

## Security boundaries

### AI may mutate
- `homelab/ai-managed-module.nix`
- `homelab/ai-secrets.nix`

### AI may observe
- validation output
- deployment state
- service logs
- pending secret requests

### AI may not access
- plaintext secrets
- `SOPS_AGE_KEY_FILE`
- protected repo files for mutation
- direct host root shell
- arbitrary journalctl/systemctl/bash on host

---

## Secret support in MCP

Recommended capabilities:

### `secrets.list_requests`
Return requested secret metadata.

### `secrets.list_pending`
Return unfulfilled requests.

### `secrets.fulfillment_status`
Show whether app-specific encrypted files exist.

Do **not** provide:
- decrypt/read secret contents
- set secret values via AI

Root fulfills secrets outside AI using:
- `scripts/fulfill-ai-secret.sh`

---

## Observability shape

Return structured data, not only raw logs.

### `deploy.status` response
Suggested fields:
- `status`
- `deploymentId`
- `hostName`
- `stablePath`
- `candidatePath`
- `rollbackDeadline`
- `rollbackReason`
- `startedAt`
- `confirmedAt`
- `rolledBackAt`
- `lastHealthReport`

### `deploy.logs` response
Suggested fields:
- `unit`
- `since`
- `lines`
- `text`

### `workspace.validate` response
Suggested fields:
- `ok`
- `checks`
- `stdout`
- `stderr`
- `exitCode`

---

## Suggested tool names

### Workspace
- `repo.read`
- `repo.write`
- `repo.diff`
- `repo.validate`
- `repo.pending_secrets`
- `repo.prepare_revision`

### Deploy
- `deploy.request`
- `deploy.status`
- `deploy.health`
- `deploy.logs`
- `deploy.confirm`
- `deploy.rollback`
- `deploy.history`

---

## Implementation phases

### Phase 1: thin broker
- repo workspace locally or in CI/devbox
- SSH-backed deploy broker
- remote status/log polling

### Phase 2: first MCP server
- workspace tools
- deploy tools
- structured JSON responses

### Phase 3: richer UX
- log streaming
- deployment timeline
- secret request dashboard
- approval gates

---

## Recommended next implementation tasks

1. write `scripts/check-ai-boundaries.sh`
2. add broker script for remote deploy/status/logs
3. add docs for pinned revision deploy workflow
4. define exact JSON schemas for MCP tool responses
5. later package these tools behind a dedicated MCP server
