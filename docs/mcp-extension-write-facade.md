# MCP extension proposal facade

## Status

Prototype/dev slice.

`homelab-mcp-extensions` is a separate MCP facade for bounded extension proposal workflows. It is **not suitable for outside-AI exposure yet**: inbound auth/scopes are intentionally deferred and must be added before any non-local/operator-dev use.

## Scope

The facade talks only to the homelab control-plane extension request APIs. It does not provide SSH, shell, arbitrary file writes, service restarts, host switching, direct deployd/socket access, or confirm/rollback tools.

Initial tools:

- `list_extension_sources`
- `list_extension_packs`
- `list_extension_requests`
- `get_extension_request`
- `propose_extension_instance`
- `validate_extension_instance`
- `request_extension_deploy`

`propose_extension_instance` creates or updates a typed control-plane extension request draft. `validate_extension_instance` re-runs control-plane validation for an existing request.

`request_extension_deploy` is the only deploy-related tool in this slice. It accepts `requestId` only and calls the existing control-plane `/api/extensions/requests/<id>/deploy` bridge. The control plane remains authoritative: it deploys only valid canary requests with fresh operator approval and routes through deployd candidate activation. MCP callers cannot override flake, host, timeout, health profiles, paths, or commands. Confirm/rollback tools are intentionally not exposed yet.

## Safety boundaries in this slice

- Existing control-plane validation remains authoritative.
- Request bodies are schema-bounded by the control plane.
- Secret-like keys and values in settings/operator policy are rejected by the control plane.
- Runtime secret paths, authorization headers, bearer tokens, and token-like values are rejected recursively before a request is stored.
- Logical secrets are metadata-only bindings; plaintext values and runtime secret paths are not accepted.
- Public exposure is rejected in the current phase.
- `request_extension_deploy` accepts only `requestId`; no flake/path/host override is accepted from MCP.
- No confirm/rollback MCP tools exist in this slice.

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
