---
name: mcp-user
description: Help an operator use and test the homelab MCP endpoints from MCP clients such as Goose, Claude Desktop, Cursor, or curl, while preserving read/write safety boundaries.
allowed-tools: read bash
---

# MCP User Skill

Use this skill when the user asks how to connect an MCP client, test MCP tools, troubleshoot MCP client errors, or understand what the homelab MCP endpoints can do.

## Current endpoints

### Read-only MCP

```text
Name: Homelab MCP
Type: HTTP / Streamable HTTP
Endpoint: https://homelab-mcp.mundus.in/mcp
Auth: none currently
Access: lan+vpn
Server: homelab-mcp-readonly
```

Expected read-only tools:

```text
get_status
list_services
list_secret_requests
get_deployd_status
get_deployd_health
get_service_logs
```

### Write-capable extension MCP

```text
Name: Homelab MCP Write
Type: HTTP / Streamable HTTP
Endpoint: https://homelab-mcp-extensions.mundus.in/mcp
Auth: none currently on Dawnstar unless `homelab.core.mcp.extensions.auth.enable` is configured
Access: lan only
Server: homelab-mcp-extensions
```

Expected write-facade tools:

```text
list_extension_sources
list_extension_packs
list_extension_requests
get_extension_request
propose_extension_instance
validate_extension_instance
request_extension_deploy
```

This endpoint is LAN-only and currently unauthenticated on Dawnstar unless optional bearer-token auth is configured with `homelab.core.mcp.extensions.auth.enable` and `auth.tokenFile`. Treat it as operator/dev-only until MCP auth/scopes are fully implemented.

## Safety rules

- Never ask an MCP client/model to use shell, SSH, restart, switch, sudo, or raw deployd commands.
- Do not request real deployment from a valid extension request unless the human explicitly asks.
- Do not expose or request plaintext secrets, bearer tokens, authorization headers, API keys, or runtime secret paths.
- Write MCP is limited to extension proposal/validation and `request_extension_deploy` only.
- Confirm that the write endpoint does **not** expose approve, confirm, rollback, shell, SSH, restart, switch, or arbitrary file-write tools.
- Use LAN-only disabled proposals for smoke tests.

## Basic curl checks

Initialize read-only endpoint:

```bash
curl -sS https://homelab-mcp.mundus.in/mcp \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}'
```

List read-only tools:

```bash
curl -sS https://homelab-mcp.mundus.in/mcp \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}'
```

List write tools when auth is disabled:

```bash
curl -sS https://homelab-mcp-extensions.mundus.in/mcp \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":3,"method":"tools/list","params":{}}'
```

If optional write-MCP bearer auth is enabled by the operator, include an Authorization header supplied by the trusted client configuration. Do not paste or log the token in chat:

```bash
curl -sS https://homelab-mcp-extensions.mundus.in/mcp \
  -H 'Authorization: Bearer <configured-token>' \
  -H 'Content-Type: application/json' \
  -d '{"jsonrpc":"2.0","id":3,"method":"tools/list","params":{}}'
```

## Goose Desktop configuration

Read-only:

```text
Extension Name: Homelab MCP
Type: HTTP
Endpoint: https://homelab-mcp.mundus.in/mcp
Timeout: 300
Auth: none
```

Write-facade:

```text
Extension Name: Homelab MCP Write
Type: HTTP
Endpoint: https://homelab-mcp-extensions.mundus.in/mcp
Timeout: 300
Auth: none unless optional bearer auth is enabled
```

If Goose reports `HTTP 404 Not Found` during initialize, verify that the endpoint includes the `/mcp` path. The bare host URL is not an MCP endpoint.

## Read-only test prompts

```text
Use the Homelab MCP server to test connectivity.

1. List the available MCP tools.
2. Call get_status and summarize the homelab status.
3. Call list_services and summarize the published services/apps.
4. Do not attempt any write, deploy, restart, shell, SSH, or secret-reading actions.
5. Report whether the MCP server is working.
```

```text
Using only the Homelab MCP tools, tell me:
- Is deployd enabled?
- How many published services/apps are listed?
- Are there any pending secret requests?
- What are the exposed service hostnames?

Do not use shell or any non-MCP tool.
```

## Write-facade test prompts

### 1. Connectivity/tool safety

```text
Use only the Homelab MCP Write tools.

1. List available tools.
2. Confirm there are no approve, confirm, rollback, shell, SSH, restart, switch, or file-write tools.
3. Call list_extension_sources, list_extension_packs, and list_extension_requests.
4. Summarize the available approved sources, packs, and current requests.
5. Do not request deployment.
```

### 2. Validate existing smoke-test request

```text
Use only the Homelab MCP Write tools.

Find the extension request named mcp-smoke-test-canary.
Call get_extension_request for it.
Then call validate_extension_instance for it.
Summarize whether it is valid, whether approval is fresh, and whether it has any deployment status.

Do not request deployment.
```

### 3. Rejection/no-echo safety

```text
Use only the Homelab MCP Write tools.

Test that unsafe deployment overrides are rejected:
Call request_extension_deploy with requestId "mcp-smoke-test-canary" and an extra field named flake set to "/should/not/be/accepted".

Report whether the tool rejected the extra field.
Do not retry without the extra field.
Do not request a real deployment.
```

### 4. Create disabled LAN-only proposal

```text
Use only the Homelab MCP Write tools.

Create or update a disabled, LAN-only test extension proposal named goose-smoke-test-canary.

Use an approved source, revision, pack, and targetHost from list_extension_sources and list_extension_packs.
Use no plaintext secrets, no runtime secret paths, no tokens, and no public exposure.
Set enabled to false.
Use a high unused test port such as 18193 if the selected pack needs a port.

After proposing it, validate it and summarize the result.

Do not request deployment.
```

### 5. Nonexistent deploy safe failure

```text
Use only the Homelab MCP Write tools.

Call request_extension_deploy for requestId "does-not-exist-canary".
Verify it fails safely.
Report whether the response exposes any deployd socket path, host filesystem path, token, bearer header, command, or flake override.

Do not call request_extension_deploy on any valid request.
```

## Known smoke-test requests

The runtime tests may leave disabled LAN-only proposals behind for inspection:

```text
mcp-smoke-test-canary
goose-smoke-test-canary
```

They should remain disabled, unapproved, and undeployed unless the operator explicitly decides otherwise.

## Maintenance requirement

When MCP server behavior changes, update this skill in the same work slice. Keep current:

- endpoint URLs and access class;
- expected tool lists;
- Goose/client configuration notes;
- safe test prompts;
- known persistent smoke-test request names;
- safety warnings around auth/scopes, deployment, secrets, and rollback.
