# MCP extension proposal facade

## Status

Prototype/dev slice.

`homelab-mcp-extensions` is a separate MCP facade for bounded extension proposal and deployd candidate lifecycle workflows. It is **not suitable for outside-AI exposure yet**: inbound auth/scopes are intentionally deferred and must be added before any non-local/operator-dev use. The approve/deploy/confirm/rollback tools are powerful write operations and should remain operator/dev-only until scoped auth is implemented.

## Scope

The facade talks only to the homelab control-plane extension request APIs. It does not provide SSH, shell, arbitrary file writes, service restarts, host switching, direct deployd/socket access, or arbitrary Nix/path lanes.

Initial tools:

- `list_extension_sources`
- `list_extension_packs`
- `list_extension_requests`
- `get_extension_request`
- `propose_extension_instance`
- `validate_extension_instance`
- `approve_extension_request`
- `request_extension_deploy`
- `confirm_extension_deploy`
- `rollback_extension_deploy`

`propose_extension_instance` creates or updates a typed control-plane extension request draft. `validate_extension_instance` re-runs control-plane validation for an existing request.

Lifecycle tools accept `requestId` only and call existing control-plane request-scoped bridges:

- `approve_extension_request` -> `/api/extensions/requests/<id>/approve`
- `request_extension_deploy` -> `/api/extensions/requests/<id>/deploy`
- `confirm_extension_deploy` -> `/api/extensions/requests/<id>/confirm`
- `rollback_extension_deploy` -> `/api/extensions/requests/<id>/rollback` with fixed reason `mcp-extension-rollback`

The control plane remains authoritative: deploy requests must be valid canary requests with fresh operator approval and route through deployd candidate activation. Confirm/rollback rely on the control plane's active deployment state and deployment id. MCP callers cannot override flake, host, timeout, health profiles, paths, commands, deployment IDs, or rollback reason.

## Safety boundaries in this slice

- Existing control-plane validation remains authoritative.
- Request bodies are schema-bounded by the control plane.
- Secret-like keys and values in settings/operator policy are rejected by the control plane.
- Runtime secret paths, authorization headers, bearer tokens, and token-like values are rejected recursively before a request is stored.
- Logical secrets are metadata-only bindings; plaintext values and runtime secret paths are not accepted.
- Public exposure is rejected in the current phase.
- Lifecycle action tools accept only `requestId`; no flake/path/host/deploymentId/reason override is accepted from MCP.
- Rollback uses a fixed sanitized MCP reason.

## Runtime

The Nix module is `homelab.core.mcp.extensions` and defaults to loopback-only:

```nix
homelab.core.mcp.extensions = {
  enable = true;
  bindAddress = "127.0.0.1";
  port = 9092;
};
```

Keep this operator/dev-only until auth/scopes are implemented and reviewed.

## Future trusted operator Nix path lane

A future write-capable MCP/control-plane lane may support trusted users proposing a reviewed Nix path or Nix-based app/module path. That lane is intentionally **not implemented** in this unauthenticated extension proposal facade and should remain separate from the generic extension interface.

Requirements for that future lane:

- gated by future auth/scopes and trusted-user identity; no unauthenticated exposure
- configured path allowlist such as repo roots or trusted roots; no arbitrary host filesystem access by default unless explicitly configured by the operator
- validate the path exists and has the expected flake/module shape before use
- run build/eval/VM checks before deploy
- route deployment only through deployd candidate/confirm/rollback flow; no direct switch
- audit records and operator confirmation gates for proposals and deploys
- secrets remain metadata-only and are not read or transported by MCP
