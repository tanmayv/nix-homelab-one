# Managed Control Plane Architecture for Dawnstar

## Related documents

- [Multi-Tenant Dashboard + Control Plane Design](./multitenant-dashboard-control-plane.md) — extends this single-appliance control-plane design into a hosted multi-tenant product with dashboard UX, privacy modes, and daemon-backed lifecycle management.
- [homelab-deployd Design](./deployd-design.md) — host-local deployment daemon design for safe switch, confirmation, and rollback.
- [homelab-deployd Task List](./deployd-task-list.md) — implementation checklist for the daemon and rollback helpers.

## Goal

Make `dawnstar` usable as a NixOS-based homelab/router appliance whose full lifecycle can be managed through an AI-assisted web UI, without requiring end users to manually run `switch` or `rollback` commands.

The design must ensure:

- config changes can be proposed and applied from a web UI
- an AI agent can inspect, edit, validate, deploy, and rollback changes
- broken candidate configs automatically roll back to the last known stable generation
- the management UI remains available even if `dawnstar` becomes unhealthy
- router/network failures do not strand the operator without recovery options

---

## Why the current setup is not enough

Today, `dawnstar` is managed directly through `nixos-rebuild switch` and manual rollback.

That works for a single expert operator, but it has a few problems for a broader appliance-style experience:

- deployment control lives on the target machine
- rollback is manual
- there is no confirmation-based safe deploy flow
- there is no durable external deployment history/control plane
- if a bad config breaks network access, the same host may become hard to manage
- if the management UI is hosted on `dawnstar`, it can break together with the target config

---

## Core design principles

1. **NixOS remains the target platform**
   - users eventually install NixOS on the appliance
   - the existing Nix flake remains the source of truth

2. **Management plane must be external**
   - the web UI and orchestration logic must not depend on `dawnstar`
   - recommended location: `vps` or another hosted control node

3. **Deployments must be confirm-or-rollback**
   - every config activation is treated as a candidate until proven healthy
   - failure to confirm within a time window triggers rollback automatically

4. **Management base must be more stable than app config**
   - the deploy agent, rollback timer, and recovery SSH path should be isolated from frequent service changes

5. **Health must be checked both locally and remotely**
   - local checks catch service/network breakage visible on the host
   - remote checks catch ingress/path failures visible from outside the host

---

## High-level architecture

```text
Browser Web UI
    |
    v
External Control Plane (recommended: VPS)
  - web app
  - API/backend
  - AI orchestration agent
  - deployment state/history DB
  - remote health checker
    |
    | authenticated control channel
    v
Dawnstar Deploy Agent
  - receives deployment requests
  - evaluates/builds/switches system generations
  - starts rollback timer
  - runs local health checks
  - confirms success or reverts automatically
```

---

## Main components

### 1. External control plane

Recommended host: `vps`.

Responsibilities:

- provide the web UI
- host chat sessions with the AI agent
- store deployment history and last-known-stable state
- render diffs before apply
- request builds/deployments on target hosts
- run remote health probes after activation
- surface rollback events and failure details

Properties:

- should stay up even if `dawnstar` is broken
- should persist state independently of the target machine
- should never require `dawnstar` to be healthy in order to show status/history

### 2. Deploy agent on `dawnstar`

A small, stable on-box agent responsible for controlled activation.

Responsibilities:

- accept authenticated deploy requests from control plane
- build or activate a specific flake revision/config snapshot
- record current and previous generation ids
- arm a rollback timer before switching
- run local health checks after switch
- cancel rollback timer only after explicit success confirmation
- rollback automatically on failure or timeout

The deploy agent should be intentionally small and stable. It is part of the management substrate, not part of day-to-day homelab service churn.

### 3. Rollback manager

Implemented via systemd timer/service or equivalent host-local watchdog.

Responsibilities:

- start countdown when a candidate generation is activated
- rollback to previous stable generation if confirmation never arrives
- rollback if local health checks fail decisively
- write durable audit logs for why rollback happened

### 4. Health-check system

Split into two layers.

#### Local checks on `dawnstar`

Examples:

- `nixos-rebuild build` / evaluation succeeds before activation
- target generation switched successfully
- `systemctl is-system-running`
- LAN interface and IP present
- upstream interface and IP/default route present
- nftables loaded
- `dnsmasq` healthy
- `nginx` healthy and listening
- WireGuard interface healthy when enabled
- key local services healthy:
  - Home Assistant
  - Mosquitto
  - Matter server
  - ttyd
  - custom status page

#### Remote checks from control plane

Examples:

- SSH still reachable
- HTTPS vhosts reachable through expected path
- public services reachable via `vps` forwarding path
- VPN path still works when required
- DNS responses match expected exposure model

A generation should only be marked stable after both local and remote checks pass.

---

## Deployment flow

### Phase 0: propose

1. user requests change in web UI
2. AI agent inspects repo and proposes diff
3. user reviews/approves diff

### Phase 1: validate

Control plane runs preflight validation such as:

- `nix flake check`
- target-specific evaluation
- optional targeted build/test steps
- optional policy checks for router-sensitive edits

If validation fails, deployment does not start.

### Phase 2: activate candidate

1. control plane sends deploy request to `dawnstar`
2. deploy agent records current stable generation
3. deploy agent arms rollback timer
4. deploy agent activates new generation
5. generation is marked `candidate`, not `stable`

### Phase 3: verify

1. local checks run on `dawnstar`
2. remote checks run from control plane
3. if checks pass, control plane sends confirmation
4. deploy agent cancels rollback timer and marks generation stable

### Phase 4: rollback on failure

If any of the following happen:

- activation fails
- local health checks fail
- control plane cannot confirm within timeout
- remote checks fail
- host becomes partially reachable but unhealthy

then:

- rollback manager switches to last stable generation
- rollback event is recorded in deployment history
- UI shows failure reason and current recovery state

---

## State model

Each deployment should move through explicit states:

- `draft`
- `validated`
- `building`
- `activating`
- `candidate`
- `verifying-local`
- `verifying-remote`
- `stable`
- `rollback-pending`
- `rolled-back`
- `failed`

This state machine should live primarily in the external control plane so the web UI remains informative even if the target host is degraded.

---

## Robustness model

### Why the UI must be external

If the UI, AI backend, or deployment state live on `dawnstar`, a broken config could take down:

- the network path
- nginx
- DNS
- the UI itself
- the chat used to recover the system

Therefore the web UI must be hosted separately, ideally on `vps`.

### Why rollback must be host-local

If rollback depends on the external control plane being able to reconnect, then a broken network config may prevent recovery.

Therefore rollback must be armed and executable locally on `dawnstar` without requiring a live round trip from the control plane.

### Why management base should be isolated

The following should be treated as protected infrastructure:

- SSH recovery path
- deploy agent
- rollback timer/service
- outbound connectivity needed to phone home
- any credentials needed for management

These should change rarely and ideally behind stronger policy checks than ordinary service config edits.

---

## Configuration classes

To reduce risk, classify config into three buckets.

### A. Management base

Examples:

- SSH
- deploy agent
- rollback manager
- host identity/auth
- minimal outbound connectivity
- health-check framework

Properties:

- highest safety requirements
- changed rarely
- stronger review gates

### B. Network/router layer

Examples:

- bridge and interface config
- firewall/NAT
- dnsmasq
- WireGuard
- public edge routing assumptions

Properties:

- high blast radius
- should trigger stricter deployment policies and longer rollback windows

### C. Application/service layer

Examples:

- Home Assistant
- Mosquitto
- nginx vhosts
- ttyd
- DLNA
- dashboard/status apps

Properties:

- more frequently changed
- can usually use normal candidate/confirm flow

---

## Safety policies

The control plane should support different deployment policies based on what changed.

### App-only changes

- normal validation
- standard rollback timeout
- normal remote checks

### Router/network changes

- stricter preflight policy
- possibly require explicit operator approval
- longer rollback timeout
- expanded health probes
- preserve fallback management access until confirmed stable

### Management-base changes

- highest review threshold
- possibly require two-step or maintenance-mode workflow
- avoid bundling with unrelated service changes

---

## Web UI design requirements

The web UI should support:

- chat with AI agent
- repo diff preview
- validation results
- deployment status timeline
- health-check results
- visible current generation and last stable generation
- manual rollback action
- audit trail of who approved what

The web UI should remain functional when `dawnstar` is:

- unreachable
- partially reachable
- running a failed candidate
- already rolled back

To achieve this, the UI should read from the control plane database/logs rather than directly depending on live host state for all views.

---

## Suggested implementation approach

### Phase 1: safe deployment substrate

Add to repo/design:

- `homelab.deploy-agent` module
- `homelab.rollback-manager` module
- local health-check script/service
- stable generation tracking
- confirm-or-rollback workflow

Goal: make CLI- or API-driven deployment safe even before building the full web UI.

### Phase 2: external control plane

Build on `vps`:

- backend API
- deployment state/history storage
- remote probe runner
- minimal web UI

Goal: browser-visible lifecycle management independent of `dawnstar`.

### Phase 3: AI-assisted workflow

Add:

- chat UI
- AI diff proposals
- approval flow
- guarded apply actions
- deployment summaries and rollback explanations

### Phase 4: policy hardening

Add:

- change classification
- stricter policies for router/management edits
- canary/staged workflows for VM -> real hardware

---

## Non-goals

This design does **not** aim to:

- make the appliance independent of NixOS
- host the primary management UI on `dawnstar`
- allow unrestricted in-place AI edits without validation or rollback guards
- treat all config changes as equally safe

---

## Relationship to the multi-tenant design

This document defines the core safe-deployment model for `dawnstar`: external control plane, host-local deploy agent, local rollback, and health-based confirmation.

The companion document [Multi-Tenant Dashboard + Control Plane Design](./multitenant-dashboard-control-plane.md) builds on top of this foundation by adding:

- hosted dashboard UX for non-Nix users
- tenant/user/host isolation
- daemon-to-control-plane registration
- privacy-preserving operating modes
- Skills/MCP and optional BYO-AI integration

## Recommended next step in this repo

Implement the architecture incrementally:

1. create NixOS modules for deploy agent, rollback manager, and health checks
2. define a host-local candidate deployment script with timeout-based auto-rollback
3. define the API/contract expected by an external control plane
4. later add the `vps`-hosted web UI and AI orchestration layer

This preserves the current flake as the source of truth while moving `dawnstar` toward an appliance-style, AI-managed lifecycle.
