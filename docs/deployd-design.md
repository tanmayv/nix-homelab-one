# homelab-deployd Design

## Related documents

- [Managed Control Plane Architecture for Dawnstar](./managed-control-plane-architecture.md)
- [Multi-Tenant Dashboard + Control Plane Design](./multitenant-dashboard-control-plane.md)
- [homelab-deployd Task List](./deployd-task-list.md)
- [homelab-deployd Socket API](./deployd-socket-api.md)
- [deployd VM Test Flow](./deployd-vm-test.md)

## Goal

Design a small host-local deployment daemon for NixOS appliances that can:

- trigger `build` and `switch`
- activate changes as a **candidate**, not immediately as stable
- automatically rollback if the candidate is not confirmed in time
- run local health checks before confirmation
- expose a simple control surface for a future dashboard, MCP server, or external control plane

This daemon is intentionally **not** responsible for:

- editing configuration
- multi-tenant control-plane logic
- dashboard UI
- chat or AI orchestration
- secrets management beyond its own local runtime needs

Those concerns should remain outside the daemon.

---

## Relationship to the repo split

This daemon belongs in a future orchestration-focused flake, separate from `flakes/homelab-services`.

Recommended future location:

- `flakes/homelab-orchestration`

That flake would eventually own:
- `nixosModules.deployd`
- `packages.deployd`
- `packages.healthcheck`
- `packages.rollback-helper`

By contrast, `flakes/homelab-services` should remain focused on routing and service modules only.

---

## Design principles

1. **Small scope**
   - the daemon should only supervise deployment lifecycle on a single host

2. **Host-local safety first**
   - rollback must work even if network access is lost

3. **Candidate-first deployment**
   - a successful `switch` does not imply success
   - a deployment becomes stable only after health checks and confirmation

4. **Independent rollback path**
   - rollback must be armed before switching
   - rollback must still happen if the daemon crashes after activation

5. **Minimal interface**
   - expose only a few well-defined actions: deploy, status, confirm, rollback, health

6. **Durable state**
   - deployment state must survive daemon restart and reboot

---

## Main components

## 1. `homelab-deployd`

A long-running service that coordinates deployment attempts.

Responsibilities:
- accept a deploy request
- lock so only one deployment runs at a time
- build the target generation
- record stable and candidate generation info
- arm rollback timer/service
- activate candidate generation
- run local health checks
- expose status
- accept confirmation or manual rollback requests

## 2. rollback helper

A small helper invoked by systemd timer/service.

Responsibilities:
- inspect current deployment state
- confirm whether candidate is still unconfirmed
- switch back to previous stable generation if needed
- persist rollback result

This should be separate from the daemon process.

## 3. healthcheck helper

A local command/script used by the daemon.

Responsibilities:
- run modular health profiles
- return structured pass/fail results
- support repeated polling during the candidate window

## 4. persistent state directory

Suggested path:
- `/var/lib/homelab-deployd`

Suggested contents:
- `state.json`
- `deployments/<id>.json`
- `locks/active`
- `logs/`
- `rollback/`

---

## Deployment lifecycle

## Step 1: request deploy

Input should include at least:
- target flake reference or approved local flake path
- target host name
- confirmation timeout
- health profiles to run
- optional deployment label or reason

The daemon should reject a deploy if:
- another deployment is already active
- state is inconsistent
- required tools or paths are unavailable

## Step 2: build

Run:

```bash
nixos-rebuild build --flake <flake>#<host>
```

If build fails:
- mark deployment `failed`
- do not switch
- keep stable generation unchanged

## Step 3: arm rollback

Before switching:
- persist rollback payload
- record previous stable generation path
- start rollback timer/service

This ordering is mandatory.

## Step 4: activate candidate

Run:

```bash
nixos-rebuild switch --flake <flake>#<host>
```

Important:
- deployd may use `nixos-rebuild` as its activation primitive, but deployd's rollback semantics come from the surrounding orchestration state, timer, and helper
- a plain operator-run `nixos-rebuild switch` outside deployd is just a normal NixOS switch and does not get candidate/confirm/timeout/health-triggered rollback behavior

If switch fails before activation completes:
- mark deployment `failed`
- preserve previous stable state

If switch succeeds:
- candidate becomes active
- deployment enters verification phase

## Step 5: local verification

Run health checks repeatedly for a bounded window.

Outcomes:
- if checks pass consistently, state becomes `awaiting-confirmation`
- if checks fail decisively, rollback immediately
- if checks never pass before timeout, rollback timer eventually fires

## Step 6: confirmation

On confirmation:
- cancel rollback timer
- promote candidate to stable
- clear candidate state
- record deployment success

## Step 7: timeout rollback

If confirmation never arrives before deadline:
- rollback helper runs via systemd timer
- previous stable generation is switched back in
- deployment is marked `rolled_back`

---

## Deployment states

Suggested states:
- `idle`
- `building`
- `switching`
- `candidate`
- `verifying`
- `awaiting_confirmation`
- `stable`
- `rollback_pending`
- `rolled_back`
- `failed`

Notes:
- `stable` describes the daemon’s final outcome for a deployment
- `candidate` and `awaiting_confirmation` are deliberately distinct from success

---

## Generation model

Track at least:
- stable generation number
- stable generation path
- previous stable generation path
- candidate generation number
- candidate generation path
- deployment id
- rollback deadline

Suggested persisted state shape:

```json
{
  "status": "awaiting_confirmation",
  "deploymentId": "2026-05-05T12-00-00Z-abc123",
  "stableGeneration": 123,
  "stablePath": "/nix/var/nix/profiles/system-123-link",
  "candidateGeneration": 124,
  "candidatePath": "/nix/var/nix/profiles/system-124-link",
  "rollbackDeadline": "2026-05-05T12:10:00Z"
}
```

---

## Health-check design

Health checks should be modular and profile-based.

## Base profile

Always useful:
- `systemctl is-system-running`
- state directory writable
- daemon process healthy enough to continue reporting

## Router profile

For `dawnstar`-style hosts:
- LAN bridge exists
- LAN IP exists
- upstream IP exists
- default route exists
- nftables loaded
- dnsmasq active

## Ingress profile

- nginx active
- ports 80/443 listening when expected
- optional local HTTP probe for known vhosts

## VPN profile

- WireGuard interface exists
- peer config loaded

## Service profile

Optional checks for:
- Home Assistant
- Mosquitto
- Matter server
- ttyd
- custom local apps

## Check behavior

The healthcheck helper should return structured output such as:
- overall status
- per-profile results
- per-check results
- timestamps

---

## Control surface

## Initial interface

For MVP, support local commands such as:
- `deploy`
- `status`
- `confirm`
- `rollback`
- `healthcheck`
- `list-generations`

## Recommended transport

Prefer a local Unix socket or root-owned CLI wrapper.

Reason:
- simple to secure
- easy to call from systemd units and later from a local/remote agent

## Future interface

A future external daemon or control plane can wrap this with:
- HTTP API
- MCP tools
- dashboard actions

But the host-local contract should stay small and stable.

---

## Systemd design

Recommended unit layout:

- `homelab-deployd.service`
- `homelab-rollback@.service`
- `homelab-rollback@.timer`

## `homelab-deployd.service`

Long-running daemon.

## `homelab-rollback@<deployment-id>.timer`

Starts at candidate activation time and fires at confirmation deadline.

## `homelab-rollback@<deployment-id>.service`

On timer fire:
- verify candidate is still active and unconfirmed
- perform rollback
- update durable state

This must work independently of the main daemon.

---

## Rollback behavior

Rollback should use the previous stable generation’s own switch script, for example:

```bash
/nix/var/nix/profiles/system-<N>-link/bin/switch-to-configuration switch
```

Properties:
- local only
- no network dependency
- no external approval dependency

---

## Concurrency and locking

Rules:
- only one deployment may be active at a time
- confirm/rollback commands must validate deployment id or active candidate
- repeated requests must be idempotent where possible

Use a durable lock file or equivalent to guard concurrent operations.

---

## Failure scenarios to handle

1. build fails
   - no switch
   - deployment marked failed

2. switch fails
   - deployment marked failed
   - stable state preserved

3. daemon crashes after arming rollback and before confirmation
   - timer still fires
   - rollback still works

4. health checks fail after switch
   - daemon triggers immediate rollback

5. host loses remote connectivity
   - timeout rollback still happens locally

6. daemon restarts mid-deployment
   - state reloaded from disk
   - active candidate/timer state reconciled

7. repeated confirm after stable
   - no-op or clear success response

---

## NixOS module sketch

Proposed option shape:

```nix
homelab.deployd = {
  enable = true;
  stateDir = "/var/lib/homelab-deployd";
  socketPath = "/run/homelab-deployd.sock";
  confirmationTimeout = "10m";
  autoConfirm = false;
  allowedFlakePaths = [ "/etc/nixos" "/home/tanmay/nix-homelab-config" ];
  healthProfiles = [ "base" "router" "ingress" "services" ];
  extraHealthCommands = [ ];
};
```

Potential extensions later:
- authentication policy
- external reporting hooks
- structured service probes
- per-host profile presets

---

## MVP implementation choice

Recommended first implementation:
- daemon in Python
- JSON state files
- systemd timer/service for rollback
- shell or Python healthcheck helper
- local CLI interface first

Reasons:
- low complexity
- easy iteration
- easy inspection during failures

A later rewrite to Rust/Go is optional if needed.

---

## Open questions

1. Should deploy requests allow arbitrary flake refs, or only a whitelist of local paths?
2. Should successful local verification auto-confirm in some modes, or always require explicit confirmation?
3. How should service-specific health checks be declared in Nix?
4. Should the daemon support `test` activation mode separately from `switch`?
5. How should generation labels be exposed to the future dashboard?

---

## Recommended next step

Before implementation, define:
- exact state file format
- exact systemd unit interactions
- CLI/API contract
- minimum health-check set for `dawnstar`
- security model for who can invoke deploy/confirm/rollback locally
