# homelab-deployd Socket API

## Goal

Document the initial local Unix socket API exposed by `homelab-deployd`.

This API is intended as the stable host-local control surface for:
- future dashboard agents
- MCP/Skills wrappers
- local administrative tooling
- higher-level orchestration layers

It is not yet a network API. It is a local machine API over a Unix domain socket.

---

## Socket path

Default:

```text
/run/homelab-deployd.sock
```

Configured by:

```nix
homelab.deployd.socketPath
```

---

## Transport

- Unix domain stream socket
- one request per connection
- one JSON response per connection
- request body should be UTF-8 JSON
- client sends request and closes write side
- server replies with JSON and closes connection

---

## Request format

Each request must be a JSON object:

```json
{
  "action": "status",
  "params": {}
}
```

### Top-level fields

- `action` — required string
- `params` — optional object, defaults to `{}`

---

## Supported actions

### `status`

Request:

```json
{
  "action": "status",
  "params": {}
}
```

Response shape:
- same as `homelab-deployd status`
- includes `ok` and `state`

---

### `reconcile`

Request:

```json
{
  "action": "reconcile",
  "params": {}
}
```

Response shape:
- `ok`
- `reconciled`
- `state`
- optional `message`

Purpose:
- reconcile persisted state with the currently active system generation
- detect stale candidate state after reboot/crash
- detect a missing rollback timer for an active candidate

---

### `list-generations`

Request:

```json
{
  "action": "list-generations",
  "params": {}
}
```

Response shape:
- `ok`
- `generations`

---

### `healthcheck`

Request:

```json
{
  "action": "healthcheck",
  "params": {
    "healthProfiles": ["base", "router"]
  }
}
```

Parameters:
- `healthProfiles` — optional list of profiles

Response shape:
- same JSON emitted by `homelab-healthcheck`

---

### `deploy`

Request:

```json
{
  "action": "deploy",
  "params": {
    "flake": "/home/tanmay/nix-homelab-config",
    "host": "dawnstar",
    "timeout": "10m",
    "healthProfiles": ["base", "router", "ingress", "vpn", "services"],
    "autoConfirm": false
  }
}
```

Parameters:
- `flake` — required absolute path
- `host` — optional if configured by module
- `timeout` — optional confirmation timeout
- `healthProfiles` — optional list of profiles
- `deploymentId` — optional explicit deployment id
- `autoConfirm` — optional boolean

Success response shape:
- `ok`
- `deploymentId`
- `status`
- `candidateGeneration`
- `rollbackDeadline`
- `rollbackUnit`
- `health`

Failure response shape:
- `ok: false`
- `error`
- optional diagnostic fields such as `deploymentId` or `health`

---

### `confirm`

Request:

```json
{
  "action": "confirm",
  "params": {
    "deploymentId": "2026-05-05T12-00-00+00-00-abc12345"
  }
}
```

Parameters:
- `deploymentId` — optional if there is exactly one active deployment in state

Response shape:
- `ok`
- `deploymentId`
- `status`

---

### `rollback`

Request:

```json
{
  "action": "rollback",
  "params": {
    "deploymentId": "2026-05-05T12-00-00+00-00-abc12345",
    "reason": "manual-rollback"
  }
}
```

Parameters:
- `deploymentId` — optional, defaults to active deployment
- `reason` — optional string

Response shape:
- same as `homelab-rollback-helper`

---

## Error model

The current implementation returns a single JSON object and closes the connection.

Typical error shape:

```json
{
  "ok": false,
  "error": "flake path is not allowed"
}
```

The API does not yet expose a formal error code enum. Initial consumers should key off:
- `ok`
- `error`
- optional diagnostic fields

---

## Example CLI usage

### Status

```bash
homelab-deployd request --action status
```

### Healthcheck

```bash
homelab-deployd request \
  --action healthcheck \
  --params '{"healthProfiles":["base","router"]}'
```

### Deploy

```bash
homelab-deployd request \
  --action deploy \
  --params '{"flake":"/home/tanmay/nix-homelab-config","host":"dawnstar"}'
```

### Confirm

```bash
homelab-deployd request \
  --action confirm \
  --params '{"deploymentId":"2026-05-05T12-00-00+00-00-abc12345"}'
```

---

## Current limitations

- no request authentication beyond local socket access control
- no streaming logs/events
- one request per connection only
- no subscription/watch mode
- no version-negotiation field yet
- no remote transport built in

---

## Recommended future extensions

- explicit protocol version field
- structured error codes
- event/log streaming
- richer reconcile/recover semantics
- idempotency metadata
- request audit metadata (`actor`, `source`, `reason`)
