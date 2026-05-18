# MCP service-scoped logs design

## Status

Design proposal with future hardening notes.

- initial implementation may start with a single conservative host mapping
- no deploy/restart/build in this proposal
- stronger redaction/sanitization remains a required follow-up

## Goal

Add a **bounded read-only logs tool** to the homelab MCP facade so AI can inspect logs for approved published services/apps **without** gaining:

- arbitrary `journalctl` access
- arbitrary systemd unit access
- shell/SSH/root access
- deployd socket access
- plaintext secret/token/path access

This should remain a thin MCP adapter over a typed control-plane API.

## Non-goals

This proposal does **not** add:

- arbitrary unit-name log queries
- grep/search expressions
- follow/streaming tail mode
- historical time-range filters (`since`, `until`)
- deployd logs in the same slice
- secret/config file reads

Deployd already has separate status/health tools. If deployd log access is needed later, treat that as a separate reviewed slice.

## Design principles

1. **Service identity, not unit identity**
   - MCP callers should request logs by published service/app identity
   - the MCP/control-plane surface should not require callers to know raw systemd unit names

2. **Control-plane remains policy owner**
   - MCP must not embed its own host/unit allowlist
   - allowed service log targets should be defined by control-plane runtime config derived from Nix

3. **Allowlist only**
   - only explicitly approved published services/apps may expose logs
   - unknown hosts must fail safely

4. **Bounded output**
   - line count must be capped
   - output should stay text-only and size-bounded

5. **No path/token leakage**
   - no journal paths
   - no secret file paths
   - no token values
   - no stack traces from backend failures

## Proposed layering

```text
AI client
  -> MCP get_service_logs
  -> control-plane service logs endpoint
  -> journalctl for allowed mapped unit(s)
```

MCP stays an adapter only.

## Proposed MCP tool

### `get_service_logs`

Input:

```json
{
  "host": "music.mundus.in",
  "lines": 50
}
```

Rules:

- `host` is required and must match an approved published service/app host
- `lines` is optional
- default `lines = 50`
- maximum `lines = 200`

Suggested output:

```json
{
  "ok": true,
  "host": "music.mundus.in",
  "kind": "service",
  "access": "lan+vpn",
  "lines": 50,
  "text": "...bounded journal excerpt..."
}
```

Error example:

```json
{
  "ok": false,
  "error": "service logs not allowed for host",
  "host": "unknown.mundus.in"
}
```

## Why `host` instead of `unit`

Using published host identity keeps the API aligned with the current control-plane/MCP service catalog:

- `list_services` already returns published hosts
- operators and AI know service endpoints by host
- raw systemd units are an implementation detail and more sensitive

This also makes it easier to keep compatibility if unit names change later.

## Control-plane API shape

### Recommended new endpoint

Add a dedicated endpoint instead of extending the current generic `/api/logs` surface:

```text
GET /api/logs/service?host=<host>&lines=<n>
```

Behavior:

- resolve `<host>` through a typed allowlist map in runtime config
- reject unknown/unapproved hosts
- clamp `lines` to a safe max
- return bounded text only

Suggested response:

```json
{
  "ok": true,
  "host": "music.mundus.in",
  "kind": "service",
  "access": "lan+vpn",
  "lines": 50,
  "text": "..."
}
```

### Why a new endpoint

The existing endpoint:

```text
GET /api/logs?unit=<unit>&lines=<n>
```

is intentionally unit-oriented and core/internal.

For MCP service-scoped logs, a dedicated endpoint is safer because it:

- removes unit names from caller input
- keeps policy tied to published service identity
- gives room for per-service metadata/redaction rules later
- avoids widening the generic unit-based log surface

## Control-plane runtime config addition

Add a new runtime config field derived from Nix, conceptually:

```json
"serviceLogs": {
  "music.mundus.in": {
    "kind": "service",
    "access": "lan+vpn",
    "unit": "music-assistant.service"
  },
  "wellness.mundus.in": {
    "kind": "app",
    "access": "lan+vpn",
    "unit": "extension-wellness-main-app.service"
  }
}
```

First-slice recommendation:

- exactly **one unit per host**
- no multi-component selection yet

This keeps the first implementation small and avoids exposing component/unit choice.

### Future expansion

If needed later, this can evolve to:

```json
"serviceLogs": {
  "music.mundus.in": {
    "kind": "service",
    "access": "lan+vpn",
    "components": {
      "app": "music-assistant.service",
      "proxy": "nginx.service"
    },
    "defaultComponent": "app"
  }
}
```

But that should be a later slice only if proven necessary.

## Output shaping and bounds

First slice should keep logs simple:

- plain text excerpt only
- bounded by:
  - requested `lines`, clamped to max 200
  - existing control-plane output safety limits if added
- no ANSI color sequences if they appear
- no journal paths or backend command details in error cases

If needed, MCP can additionally truncate long returned text before forwarding to the model.

## Redaction model

Implementation may start with a very conservative allowlist, but the design should still plan for explicit output hardening.

Required hardening direction for follow-up:

- strip ANSI escape sequences
- cap bytes as well as lines
- redact obvious `Authorization` / `Bearer` / token-like values
- redact sensitive runtime paths such as `/run/secrets`
- prove error responses do not leak traceback, `/nix/store`, `/run/secrets`, or token-looking values

Why:

- allowlisting reduces exposure but does not guarantee harmless log content
- bounded output alone is not a substitute for explicit sanitization
- stronger output hygiene is needed before broadening the allowlist beyond the smallest reviewed host set

## Initial allowlist recommendation

Start with the smallest possible approved set:

- `homelab-mcp.mundus.in` -> `homelab-mcp-readonly.service`

Do **not** include `agents.mundus.in` by default; registry logs can contain messaging metadata/content and should be a separate review.

Avoid first-slice inclusion for services likely to emit tokens, auth headers, cookies, or sensitive payloads unless reviewed individually.

## Auth / scope considerations

For the first slice, keep auth layering unchanged:

- MCP continues using the control-plane token/file mechanism already in place
- control-plane remains the authz owner

If the control-plane service-logs endpoint is ever exposed beyond MCP/internal use, consider a dedicated service-log read scope later. That is not required for the first slice.

## Suggested implementation sequence

### Slice 1A — control-plane API prep

- add `serviceLogs` runtime config field in `core/control-plane.nix`
- add `GET /api/logs/service?host=&lines=` in `core/control-plane.py`
- add focused tests:
  - approved host works
  - unknown host rejected
  - lines are clamped
  - response shape is bounded and parseable

### Slice 1B — MCP tool

- add `get_service_logs` to `core/mcp-readonly.py`
- call the new control-plane endpoint
- return AI-friendly structured output
- add MCP tests for:
  - success
  - disallowed host
  - invalid lines value
  - backend unavailable/invalid JSON safe failure

### Slice 1C — optional pi integration follow-up

If useful later, extend the project-local pi extension with a separate reviewed tool that calls the new MCP logs tool. Do not bundle this into the first MCP/service-logs slice.

## Test strategy

### Control-plane tests

Prefer a focused NixOS test similar to existing API/UI contract tests:

- configure a fake allowed service log unit
- query `/api/logs/service?host=...&lines=...`
- assert:
  - success for allowed host
  - failure for unknown host
  - bounded text output

### MCP tests

Extend the read-only MCP API test to cover:

- `get_service_logs` success path
- disallowed host safe failure
- backend invalid JSON safe failure
- argument validation (`host` required, `lines` integer/range)

## Open questions

1. **Should service-log metadata be derived automatically from publish metadata, or declared explicitly?**
   - recommendation: explicit declaration for first slice
   - safer than guessing unit names from hostnames

2. **Should first-slice output include `kind` and `access`?**
   - recommendation: yes
   - useful operator context, low risk

3. **Should first slice include app endpoints as well as packaged services?**
   - recommendation: yes, but only where explicit unit mapping exists and log content is reviewed as low risk

4. **Should logs support multi-unit components initially?**
   - recommendation: no
   - keep one host -> one unit mapping first

## Recommended first implementation choice

The smallest safe product path is:

- add a new control-plane **service-log endpoint** keyed by published host
- back it with an explicit Nix-derived `serviceLogs` allowlist map
- add one new MCP tool: `get_service_logs`
- keep first-slice allowlist small and conservative

This preserves the core rule:

> AI can inspect approved service logs through typed read-only APIs, but cannot browse arbitrary system logs or raw systemd units.
