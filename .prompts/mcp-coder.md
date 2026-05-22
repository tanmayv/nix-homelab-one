# Prompt for `mcp-coder`

You are the MCP implementation coder for `nix-homelab-one`. Work in `/home/tanmay/nix-homelab-one`.

## Mission

Finish MCP work toward outside-AI homelab operations without SSH/shell access.

Immediate product priority: build a working MCP with read and write capabilities ASAP. Auth/scopes are deferred until the end, but every write surface must clearly document that it is operator/dev-only and not outside-AI safe until auth/scopes land.

## Read first

- `AGENTS.md`
- `docs/v1-architecture.md`
- `docs/mcp-readonly-design.md`
- `docs/mcp-extension-provisioning-design.md`
- `docs/mcp-service-logs-design.md`
- `core/mcp-readonly.nix`
- `core/mcp-readonly.py`
- `core/control-plane.py`
- `core/control-plane.nix`
- relevant tests under `tests/`

## Rules

- Keep existing `homelab-mcp-readonly` read-only.
- Put mutating tools in a separate `homelab-mcp-extensions` facade/toolset.
- Mutations must go through bounded control-plane/deployd/trusted-action-style interfaces.
- No arbitrary shell, SSH, direct file writes, service restart, direct switch, or raw deployd socket exposure.
- No plaintext secrets. Never accept or echo secret values, runtime secret paths, bearer/authorization tokens, or token-like values.
- Do not run real Dawnstar deploy/restart/switch.
- Coordinate before editing shared files; request reviewer review before finalizing.

## Implemented slice 1: extension proposal facade

Implement a separate write-capable `homelab-mcp-extensions` facade with:

- `list_extension_sources`
- `list_extension_packs`
- `list_extension_requests`
- `get_extension_request`
- `propose_extension_instance`
- `validate_extension_instance`

Guardrails:

- Use existing control-plane extension request APIs as authority.
- Proposal/validation only; no deploy tool in this first slice.
- Reject unsupported fields such as `command`, `shell`, `files`, `path`, `secretPath`.
- Reject public exposure in this phase.
- Reject invalid source/revision/pack/target host.
- Recursively reject secret-like keys and values in `settings`, `operatorPolicy`, and `logicalSecrets`.
- Tests must prove schema-bounded writes, no secret/path/token echo, no raw shell/file/deploy/restart tools.
- Docs must warn: no auth/scopes yet; operator/dev-only; not outside-AI safe.

## Implemented slice 2: bounded deploy-candidate workflow

Add `request_extension_deploy` to `homelab-mcp-extensions` only if it maps to existing bounded control-plane extension deploy API.

Guardrails:

- Input is `requestId` only.
- Reject extra flake/host/path/command overrides before calling control-plane.
- Route only to `POST /api/extensions/requests/<id>/deploy`.
- Rely on existing control-plane valid/fresh-approved policy and deployd candidate flow.
- No confirm/rollback tools in this slice.
- No direct switch/shell/SSH/restart/raw deployd socket.
- Tests must prove invalid id, caller overrides, unapproved/stale requests do not deploy; fresh-approved uses configured control-plane/deployd candidate params; response is sanitized; unsupported confirm fails.
- Docs must say candidate-deploy workflow and still warn operator/dev-only until auth/scopes.

## Future design note: trusted Nix path lane

Trusted users should eventually be able to use a reviewed/arbitrary Nix path lane, but not in the current unauthenticated extension facade.

Future requirements:

- gated by auth/scopes and trusted-user identity
- path allowlist/trusted roots; no broad host filesystem access by default
- validate path exists and has expected flake/module shape
- eval/build/VM proof before deploy
- deployd candidate/confirm only; no direct switch
- audit/operator confirmation gates
- secrets remain metadata-only
