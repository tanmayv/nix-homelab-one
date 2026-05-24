# MCP extension proposal facade

## Status

Prototype/dev slice.

`homelab-mcp-extensions` is a separate MCP facade for bounded extension proposal and deploy-candidate request workflows. It is **not suitable for outside-AI exposure yet**: inbound auth/scopes are intentionally deferred and must be added before any non-local/operator-dev use. Write operations remain operator/dev-only until scoped auth is implemented.

## Scope

The facade talks only to the homelab control-plane extension request APIs. It does not provide SSH, shell, arbitrary file writes, service restarts, host switching, direct deployd/socket access, or arbitrary Nix/path lanes.

Initial tools:

- `list_extension_sources`
- `list_extension_packs`
- `list_extension_requests`
- `get_extension_request`
- `propose_extension_instance`
- `validate_extension_instance`
- `request_extension_deploy`

`propose_extension_instance` creates or updates a typed control-plane extension request draft. `validate_extension_instance` re-runs control-plane validation for an existing request.

`request_extension_deploy` accepts `requestId` only and calls the existing control-plane request-scoped deploy bridge:

- `request_extension_deploy` -> `/api/extensions/requests/<id>/deploy`

The control plane remains authoritative: deploy requests must be valid canary requests with fresh operator approval and route through deployd candidate activation. MCP callers cannot override flake, host, timeout, health profiles, paths, commands, deployment IDs, or rollback reason. Approve, confirm, and rollback MCP tools are intentionally deferred in this slice until scoped auth/approval policy is implemented.

## Safety boundaries in this slice

- Existing control-plane validation remains authoritative.
- Request bodies are schema-bounded by the control plane.
- Secret-like keys and values in settings/operator policy are rejected by the control plane.
- Runtime secret paths, authorization headers, bearer tokens, and token-like values are rejected recursively before a request is stored.
- Logical secrets are metadata-only bindings; plaintext values and runtime secret paths are not accepted.
- Public exposure is rejected in the current phase.
- `request_extension_deploy` accepts only `requestId`; no flake/path/host/deploymentId/reason override is accepted from MCP.
- `approve_extension_request`, `confirm_extension_deploy`, and `rollback_extension_deploy` are unsupported in this slice.

## Human review and approval

Human operators review MCP/AI-created extension requests in the control-plane dashboard's **Extensions** section, backed by:

- `GET /api/extensions/requests`
- `GET /api/extensions/requests/<id>`
- `POST /api/extensions/requests/<id>/approve`

The UI shows sanitized request/review fields only: `requestId`, `instanceId`, `targetHost`, `sourceId`, `revision`, `packId`, `mode`, `enabled`, validation state/summary, approval state/freshness/`approvedAt`, deployment status/id when present, and publish host/access. Settings, logical secrets, and operator policy remain subject to the control-plane API sanitization and must not contain plaintext secrets, runtime secret paths, bearer tokens, or token-like values.

Approval is tied to the exact stored `requestHash`. If a request changes, the recomputed hash no longer matches the approval's hash and approval becomes stale; deploy eligibility requires a valid request with fresh approval inside the configured approval TTL. This prevents replaying approval for a materially changed proposal.

Approval remains a control-plane operator UI/API action only. The MCP extension facade deliberately does **not** expose `approve_extension_request`, `confirm_extension_deploy`, or `rollback_extension_deploy` in this slice.

## Runtime

The Nix module is `homelab.core.mcp.extensions` and defaults to loopback-only with MCP auth disabled:

```nix
homelab.core.mcp.extensions = {
  enable = true;
  bindAddress = "127.0.0.1";
  port = 9092;
  auth.enable = false;
};
```

Optional inbound bearer-token auth can be enabled for `POST /mcp` without putting the token value in Nix or the runtime JSON config:

```nix
homelab.core.mcp.extensions.auth = {
  enable = true;
  tokenFile = "/run/secrets/homelab-mcp-extensions-token";
};
```

When enabled, `initialize`, `tools/list`, and `tools/call` require `Authorization: Bearer <token read from tokenFile>`. `/health` remains unauthenticated and does not reveal the token file path or value. Missing, empty, or unreadable token files fail closed with sanitized JSON-RPC errors.

Dawnstar's LAN write endpoint is currently unauthenticated unless this option is configured, so keep it operator/dev-only and LAN-scoped until auth/scopes are fully implemented and reviewed.

## Future trusted operator Nix path lane

A future write-capable MCP/control-plane lane may support trusted users proposing a reviewed Nix path or Nix-based app/module path. That lane is intentionally **not implemented** in this extension proposal facade and should remain separate from the generic extension interface.

Requirements for that future lane:

- gated by future auth/scopes and trusted-user identity; no unauthenticated exposure
- configured path allowlist such as repo roots or trusted roots; no arbitrary host filesystem access by default unless explicitly configured by the operator
- validate the path exists and has the expected flake/module shape before use
- run build/eval/VM checks before deploy
- route deployment only through deployd candidate/confirm/rollback flow; no direct switch
- audit records and operator confirmation gates for proposals and deploys
- secrets remain metadata-only and are not read or transported by MCP
