# Pi MCP integration plan

Status: proposal for review before implementation.

## Goal

Expose a small safe subset of homelab read-only visibility inside pi by calling the deployed MCP endpoint:

- `https://homelab-mcp.mundus.in/mcp`

This is for operator/AI visibility only. It must not add any write, deploy, shell, SSH, or secret-reading capability.

## Recommendation

Use a **pi extension**, not a skill-only wrapper, for the first integration slice.

Why:
- pi extensions can register real tools callable by the model
- the extension can call the MCP HTTP endpoint directly with `fetch`
- no shell/CLI wrapper is needed in v1
- a skill can still be added later for operator workflow guidance, but the safe callable surface should live in an extension

## Placement

First implementation should be **project-local** for fast review/testing:

- `.pi/extensions/homelab-mcp-readonly.ts`

After it proves useful, it can be moved to:
- `~/.pi/agent/extensions/` for workstation-wide use, or
- a small pi package for reuse/distribution

## Proposed v1 scope

Expose only two pi tools in the first slice:

1. `homelab_get_status`
   - calls MCP tool `get_status`
   - returns platform summary only

2. `homelab_list_services`
   - calls MCP tool `list_services`
   - returns published service/app visibility with already-redacted upstreams from the published MCP endpoint

## Explicit non-goals for v1

Do **not** expose:
- `list_secret_requests`
- `get_deployd_status`
- `get_deployd_health`
- any mutating MCP method/tool
- any shell/SSH transport
- any token/secret/path handling inside pi

These can be reviewed later as separate slices if desired.

## Transport / auth assumptions

- transport: HTTPS to `homelab-mcp.mundus.in`
- access boundary: LAN/VPN reachability and existing homelab publication policy
- no plaintext secret or token configuration inside the pi extension

If MCP auth is added later, that should be a separate reviewed design slice before expanding the pi extension.

## Tool behavior

Each pi tool should:
- issue MCP `initialize` lazily if needed, or directly call `tools/call`
- send strict object arguments only
- fail safely on network/MCP errors
- return concise text plus structured details
- avoid surfacing stack traces or internal path details

## Suggested UX

Tool names should be explicit and narrow:
- `homelab_get_status`
- `homelab_list_services`

Each tool should include:
- a short `promptSnippet`
- prompt guidelines steering the model to use these tools for homelab visibility instead of guessing

## Minimal implementation shape

The extension would:
- register two custom pi tools
- implement a tiny shared `callMcp(name, arguments)` helper using `fetch`
- POST JSON-RPC requests to `/mcp`
- parse `structuredContent` from the MCP result payload
- return pi tool results with concise human-readable summaries

## Validation approach

First implementation slice should validate locally on the current machine by:
- loading the project-local extension in pi
- confirming the two tools register
- calling both tools successfully against the live published MCP endpoint
- checking safe failure behavior when endpoint is unavailable

No Dawnstar config change should be needed for this slice.

## Follow-up options

Later, in separate reviewed slices, we could consider:
- adding a companion skill with workflow guidance
- packaging the extension as a reusable pi package
- selectively exposing additional read-only MCP tools if policy allows
