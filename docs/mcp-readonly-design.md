# MCP Read-Only Facade Design

## Status

Review-only design.

- No implementation yet
- No deploy/restart/switch
- Intended to follow the current `control.mundus.in` / control-plane deployment once that work is reachable and stable on `dawnstar`

---

## Goal

Provide a **read-only MCP facade** for AI agents that exposes bounded homelab observability from `dawnstar` **without** giving AI agents:

- SSH access
- shell access
- root access
- direct `systemctl` / `journalctl` access
- deployd socket access
- plaintext secret values
- secret file paths or runtime secret internals

This MCP layer is an **AI-facing adapter only**.

Authoritative layers remain:
- `homelab-control-plane` for typed API policy and authz
- `homelab-deployd` for deploy/health/rollback authority

---

## Placement and trust boundaries

### Proposed layering

```text
AI client
  -> MCP facade
  -> localhost control-plane API
  -> homelab-deployd / local inventory sources
```

### Boundary rules

#### MCP facade
- translates MCP tool calls into a small allowlist of control-plane API calls
- normalizes responses into AI-friendly shapes
- applies additional output redaction where needed
- does **not** become the policy owner
- does **not** talk to deployd directly in the first slice

#### Control plane
- remains the canonical typed API surface
- remains responsible for:
  - deploy scopes
  - secret metadata shaping
  - allowed log units
  - config write validation
  - deploy request semantics

#### Deployd
- remains the only deployment authority
- MCP must not bypass it
- later mutating MCP deploy tools must still route through control-plane -> deployd

#### Secrets
- MCP exposes metadata/status only
- MCP never returns:
  - values
  - tokens
  - file contents
  - local paths
  - ownership/mode metadata
  - restart unit metadata

---

## Transport choice

### First-slice choice: loopback-only HTTP MCP service

For the first Dawnstar slice, prefer a **long-lived MCP HTTP service bound to `127.0.0.1` only**.

Rationale:
- composes naturally with the existing localhost control-plane HTTP API
- easier to run as a hardened systemd service on `dawnstar`
- easier to place behind a future broker or reverse proxy later
- avoids shell/stdin process orchestration as a primary host integration path

### Why not network publication yet

First implementation should **not** publish MCP over LAN/VPN.

If/when network publication is added later:
- it must stay separate from control-plane authority
- it must require explicit auth
- it must use runtime-provided credentials, not Nix-store plaintext
- it should likely gain a `redactUpstreams`-style option before non-loopback publication

### Alternative considered

`stdio` MCP is safer in some environments, but is not the preferred first Dawnstar runtime because this slice is meant to model a host-local daemon that a later broker can call without shelling into the host.

---

## Initial tool set

Keep the first tool set narrow.

### 1. `get_status`

Input:
```json
{}
```

Output:
```json
{
  "ok": true,
  "hostname": "dawnstar",
  "domain": "mundus.in",
  "version": "string",
  "deploydEnabled": true,
  "serviceCount": 12,
  "dnsRecordCount": 20,
  "secretRequestCount": 4,
  "pendingSecretCount": 1
}
```

Backend:
- `GET /api/status`

Notes:
- minimal normalization only
- safe topology summary for AI use

### 2. `list_services`

Input:
```json
{}
```

Output:
```json
{
  "ok": true,
  "summary": {
    "total": 8,
    "services": 5,
    "apps": 3,
    "public": 1,
    "lanVpn": 2,
    "lan": 5,
    "websockets": 1
  },
  "services": [
    {
      "kind": "service",
      "host": "ha.mundus.in",
      "access": "lan+vpn",
      "upstream": "http://127.0.0.1:8123",
      "websockets": true
    }
  ]
}
```

Backend:
- `GET /api/services`

Notes:
- for the first **loopback-only** slice, including `upstream` is acceptable because the control-plane already exposes it
- upstreams should be treated as **semi-sensitive**
- before any later publication, add a future `redactUpstreams` option or equivalent behavior review

### 3. `list_secret_requests`

Input:
```json
{
  "status": "all | pending | present"
}
```

Default:
```json
{ "status": "all" }
```

Output:
```json
{
  "ok": true,
  "summary": {
    "total": 4,
    "pending": 1,
    "present": 3
  },
  "items": [
    {
      "name": "wellness-app-env",
      "app": "extension-wellness-main",
      "requestedBy": "wellness-main",
      "description": "runtime env blob",
      "exists": false
    }
  ]
}
```

Backend:
- `GET /api/secrets/inventory`

### Secret redaction rule

This tool must be **allowlist-based**, not denylist-based.

Returned fields are limited to:
- `name`
- `app`
- `requestedBy`
- `description`
- `exists`

Even if control-plane later grows more secret fields, MCP must **not** pass them through automatically.

### 4. `get_deployd_status`

Input:
```json
{}
```

Output:
```json
{
  "ok": true,
  "status": "candidate | stable | idle | failed | unknown",
  "deploymentId": "string|null",
  "result": {
    "...": "raw deployd status payload"
  }
}
```

Backend:
- `GET /api/deployd/status`

Notes:
- keep raw deployd payload nested under `result`
- only minimal normalization at top level

### 5. `get_deployd_health`

Input:
```json
{}
```

Output:
```json
{
  "ok": true,
  "result": {
    "ok": true,
    "checks": []
  }
}
```

Backend:
- `GET /api/deployd/health`

Notes:
- preserve raw health payload under `result`

---

## Explicitly deferred from the first slice

Do **not** include yet:
- `list_dns_records`
- any logs tool
- deploy request / confirm / rollback MCP tools
- secret fulfillment tools
- any config-write tool
- arbitrary inventory browsing beyond the narrow set above

Reasons:
- logs need output size limits, allowlist review, and redaction policy
- deployment mutation should come only after the read-only facade proves safe
- DNS is useful but not necessary for the first MCP slice

---

## Nix module shape and files

### Proposed files

- `core/mcp-readonly.nix`
- `core/mcp-readonly.py`
- `tests/mcp-readonly-api.nix`
- `docs/mcp-readonly-design.md`

### Proposed option shape

```nix
homelab.core.mcp.readOnly = {
  enable = mkEnableOption "read-only MCP facade for AI agents";

  bindAddress = mkOption {
    type = types.str;
    default = "127.0.0.1";
  };

  port = mkOption {
    type = types.port;
    default = 9091;
  };

  transport = mkOption {
    type = types.enum [ "http" ];
    default = "http";
  };

  controlPlane = {
    baseUrl = mkOption {
      type = types.str;
      default = "http://127.0.0.1:9080";
    };

    tokenFile = mkOption {
      type = types.nullOr types.path;
      default = null;
    };
  };

  publish = {
    enable = mkEnableOption "publish MCP facade";

    host = mkOption {
      type = types.str;
      default = "mcp.${config.homelab.core.network.router.domain}";
    };

    access = mkOption {
      type = types.enum [ "lan" "lan+vpn" "public" ];
      default = "lan+vpn";
    };
  };

  redactUpstreams = mkOption {
    type = types.bool;
    default = false;
  };

  allowedTools = mkOption {
    type = types.listOf (types.enum [
      "get_status"
      "list_services"
      "list_secret_requests"
      "get_deployd_status"
      "get_deployd_health"
    ]);
    default = [
      "get_status"
      "list_services"
      "list_secret_requests"
      "get_deployd_status"
      "get_deployd_health"
    ];
  };
};
```

### Notes on module scope

- module lives under `homelab.core.*` because it is protected core plumbing
- `publish.enable` may exist in the option schema, but should default to `false`
- first implementation should **not** enable publication on `dawnstar`

---

## Runtime and auth model

### First-slice runtime

- systemd service on `dawnstar`
- binds to `127.0.0.1:9091`
- talks to `http://127.0.0.1:9080`
- no non-loopback listener

### Control-plane auth reality

Current control-plane auth tokens are presently **test-injected** in VM scenarios.
The deployed Dawnstar control-plane may currently run with **no `authTokens` configured**.

The design should handle this honestly:

#### First loopback-only slice
- MCP may call localhost control-plane without a token **if** control-plane auth is still disabled there
- this is acceptable only because the MCP service is also loopback-only in the first slice

#### Later hardened slice
When control-plane or MCP is published beyond loopback:
- control-plane must require auth
- MCP must use a **runtime credential** to call control-plane
- credential source must not place plaintext tokens in the Nix store

Acceptable later credential patterns:
- `sops-nix` secret materialization to `/run/secrets/...`
- systemd `LoadCredential`
- other runtime-only secret injection

Not acceptable:
- plaintext tokens embedded in Nix source
- tokens in store paths

---

## Systemd hardening plan

The MCP service should run as an unprivileged dedicated identity or `DynamicUser` if feasible.

Recommended hardening:
- `NoNewPrivileges=true`
- `ProtectSystem=strict`
- `ProtectHome=true`
- `PrivateTmp=true`
- `PrivateDevices=true`
- `ProtectKernelTunables=true`
- `ProtectKernelModules=true`
- `ProtectControlGroups=true`
- `RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6`
- `LockPersonality=true`
- `MemoryDenyWriteExecute=true`
- `RestrictRealtime=true`
- `SystemCallArchitectures=native`
- no shell wrapper as the runtime entrypoint
- no writable state except what is strictly required for logging/runtime

The service should not need:
- write access to the repo
- write access to `/etc`
- access to deployd socket directly
- access to secret contents beyond an optional control-plane token file

---

## Error handling and redaction rules

The MCP facade must fail safely.

### Error responses must not leak
- local filesystem paths
- secret metadata beyond the allowlist above
- stack traces
- raw Python exceptions
- upstream token/header values

### Unsupported tools
- reject with a structured `unsupported tool` error
- do not attempt fallback execution

### Backend failure handling
If control-plane is unavailable, malformed, or returns invalid JSON:
- return a structured MCP error
- do not include stack traces
- do not include local paths
- do not include raw secret internals from partial payloads

---

## Tests

### Unit / contract tests

Prove:
- `list_secret_requests` returns only:
  - `name`
  - `app`
  - `requestedBy`
  - `description`
  - `exists`
- unsupported tools are rejected cleanly
- invalid or unavailable backend behavior maps to safe MCP errors
- no local paths, stack traces, secret internals, or token-like fields leak in errors

### VM tests

Bring up a deployd/control-plane fixture and verify:
- `get_status` proxies expected status summary
- `list_services` returns the expected normalized shape
- `list_secret_requests` returns metadata only and no secret internals
- `get_deployd_status` proxies and nests raw deployd payload under `result`
- `get_deployd_health` proxies and nests raw health payload under `result`

### Negative cases

Include checks for:
- unavailable backend
- invalid JSON backend response
- missing or insufficient control-plane scope when auth is enabled
- future richer control-plane secret inventory still being redacted by MCP

---

## Rollout plan

1. First get the current approved control-plane changes pushed and deployed on `dawnstar` through `homelab-deployd`.
2. Land this docs-only MCP design update.
3. Implement the MCP facade as a loopback-only read-only service.
4. Add unit and VM tests proving proxy behavior and redaction.
5. Optionally enable on `dawnstar` loopback only for local/manual MCP client testing.
6. Later, add control-plane auth runtime credentials and only then consider non-loopback publication.
7. Only after the read-only slice proves stable should later MCP mutation tools be considered.

---

## Explicit non-goals for the first slice

- no deploy/confirm/rollback MCP tools
- no logs tool
- no DNS tool
- no shell or SSH bridge
- no direct journald access
- no secret fulfillment or secret write APIs
- no plaintext secret readback
- no public or LAN/VPN exposure
- no policy duplication that bypasses control-plane authz
- no replacement of deployd authority
