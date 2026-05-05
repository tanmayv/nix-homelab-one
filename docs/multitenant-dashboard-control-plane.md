# Multi-Tenant Dashboard + Control Plane Design

## Related documents

- [Managed Control Plane Architecture for Dawnstar](./managed-control-plane-architecture.md) — foundational safe-deployment design covering external orchestration, host-local rollback, and candidate confirmation for a single managed appliance.
- [homelab-deployd Design](./deployd-design.md) — deploy daemon design that provides the host-local execution and rollback substrate used by the control plane.
- [homelab-deployd Task List](./deployd-task-list.md) — phased implementation plan for the daemon/tooling layer.

## Goal

Design a multi-tenant management system for NixOS-based homelab/router appliances where:

- end users do **not** need Nix knowledge
- deployments are safe by default
- rollback is automatic when a candidate config is unhealthy
- users can manage hosts from a dashboard you operate
- users may also bring their own AI/chat UI through Skills/MCP
- user configuration can remain private from the control-plane operator when desired

This document describes the architecture for:

- hosted multi-tenant dashboard
- host-side daemon/agent
- deployment and rollback lifecycle
- privacy modes
- MCP/Skills integration
- demo mode and production mode

---

## Relationship to the foundational control-plane design

This document assumes the safe deployment model described in [Managed Control Plane Architecture for Dawnstar](./managed-control-plane-architecture.md):

- external control plane remains available when the host is unhealthy
- host-local daemon can deploy and rollback independently
- every deployment is candidate-first and confirm-or-rollback
- health is evaluated locally and remotely

This document extends that base model into a productized system with:

- multi-tenant isolation
- hosted dashboard UX
- service visualization
- generation history for non-Nix users
- privacy modes
- Skills/MCP compatibility

## Product model

The system is split into two planes:

### 1. Hosted control plane
Operated by you.

Responsibilities:
- user authentication
- tenant isolation
- dashboard UI
- deployment orchestration
- service and topology visualization
- generation history
- health status and alerts
- optional AI/chat backend
- optional relay/broker for remote agents

### 2. Managed appliance plane
Runs on customer-owned NixOS hosts.

Responsibilities:
- local deployment execution
- timed auto-rollback
- local health checks
- service inventory reporting
- generation tracking
- secure registration to the control plane

---

## Core principles

1. **NixOS is the implementation layer, not the user interface**
   - users operate with dashboard concepts like services, versions, health, deploy, rollback
   - raw Nix terms should be hidden by default

2. **The dashboard must stay up even if the appliance is broken**
   - dashboard and deployment state must live outside the managed host

3. **Rollback must be executable locally**
   - if the network config breaks, the host must still be able to revert without waiting for the control plane

4. **Multi-tenancy must isolate users strictly**
   - repos, logs, secrets, host credentials, AI context, and metadata must be tenant-scoped

5. **Privacy is a first-class mode**
   - users should be able to manage deployments without necessarily exposing plaintext config to you

6. **Dashboard-first, MCP-compatible**
   - the hosted dashboard is the primary UX for non-technical users
   - Skills/MCP remain a supported automation and BYO-AI interface

---

## High-level architecture

```text
+------------------------------+
| Hosted Dashboard             |
| - service inventory          |
| - generations                |
| - deploy / rollback actions  |
| - chat / AI panel (optional) |
+---------------+--------------+
                |
                v
+------------------------------+
| Multi-Tenant Control Plane   |
| - auth / RBAC                |
| - tenant / host registry     |
| - deployment orchestrator    |
| - health aggregation         |
| - audit + history            |
| - MCP / Skills API           |
| - optional relay            |
+---------------+--------------+
                |
                | outbound HTTPS / WebSocket preferred
                v
+------------------------------+
| Host Daemon on NixOS         |
| - register host              |
| - execute build/switch       |
| - arm rollback timer         |
| - run local health checks    |
| - report services/status     |
| - rollback on timeout/fail   |
+------------------------------+
```

---

## Tenancy model

Primary hierarchy:

- **Tenant**
  - one customer/org/home
- **Users**
  - members of a tenant
- **Sites** (optional)
  - physical location/home/lab
- **Hosts**
  - managed appliances such as `dawnstar`, optional `vps`, demo VM
- **Deployments**
  - versioned deployment attempts on a host
- **Generations**
  - stable/candidate/rolled-back versions known to the host and control plane

Each tenant must have isolated:
- users and sessions
- host registration tokens
- deployment history
- inventory and topology metadata
- AI context
- configuration storage references
- secrets references

---

## Main components

## 1. Hosted dashboard

This is the primary UI for users who should not need Nix knowledge.

### Required screens

#### Overview
Show:
- host health summary
- current version
- last stable version
- active alerts
- quick actions

#### Services
Show:
- configured services
- access level: LAN / LAN+VPN / public
- upstream target
- exposure path
- health status
- endpoint URLs

#### Topology
Visualize:
- internet
- VPS edge (if present)
- managed host
- LAN
- VPN
- reverse proxy
- published services

This should explain the system in appliance/network terms rather than Nix module terms.

#### Deployments
Show:
- validation result
- build status
- active candidate
- rollback timer state
- deployment logs
- diff/summary of changes

#### Generations / Versions
Show:
- current running generation
- last stable generation
- prior versions
- switch target actions
- rollback lineage

The dashboard may label these as “versions” while still mapping them to Nix generations internally.

#### Activity / Audit
Show:
- who triggered changes
- AI-suggested vs user-triggered actions
- confirmations
- rollbacks
- errors

### Required actions

Dashboard users should be able to trigger:
- validate
- build
- deploy candidate
- confirm stable
- rollback to last stable
- switch to a prior stable version
- refresh health status
- optionally restart a service

These should be exposed without requiring any shell or Nix commands.

---

## 2. Multi-tenant control plane backend

The backend coordinates all operations and stores durable state.

Responsibilities:
- auth and RBAC
- tenant and host registry
- dashboard APIs
- deployment state machine
- orchestration of daemon commands
- remote health checks
- audit logs
- optional AI backend
- optional MCP server / Skills endpoint

### Suggested subsystems

#### API service
- REST and/or GraphQL for dashboard
- authenticated endpoints for daemon registration and reporting

#### Orchestrator
- creates deployment jobs
- tracks state transitions
- collects local and remote health results
- decides whether to confirm or mark failure

#### State store
- Postgres for tenants, users, hosts, deployments, generations, audit logs

#### Event/log store
- streaming logs, deployment output, daemon reports

#### Remote probe runner
- checks ingress and end-to-end service reachability from outside the host

#### MCP / Skills surface
- lets external chat clients operate on the same primitives used by the dashboard

---

## 3. Host daemon

A small, stable service running on the NixOS appliance.

### Responsibilities
- register host to tenant/control plane
- maintain outbound connection to control plane
- receive commands
- evaluate/build/deploy requested revisions or local config state
- arm rollback timer before activation
- run local health checks after activation
- confirm/cancel rollback when told to do so
- rollback automatically if timeout or severe local failure occurs
- report service inventory and host state

### Why a daemon is necessary

It provides a stable management substrate independent from day-to-day application config. This is critical for router appliances where a broken network or service change could otherwise remove the operator’s recovery path.

### Recommended transport

Prefer outbound-only connectivity from the appliance:
- HTTPS long-poll
- WebSocket over HTTPS
- or a managed tunnel

Avoid depending on inbound home-network access.

---

## Deployment lifecycle

Every deploy should be treated as a candidate until proven healthy.

### Step 1: plan
- dashboard or AI requests change/deploy
- control plane computes deployment plan
- risk level is classified

### Step 2: validate
- flake evaluation and policy checks run
- if validation fails, stop here

### Step 3: activate candidate
- control plane tells daemon to deploy
- daemon records previous stable generation
- daemon arms rollback timer
- daemon activates candidate generation
- candidate is reported as active but unconfirmed

### Step 4: verify
Local verification:
- system reaches expected running state
- network interfaces/routes exist
- dnsmasq/nginx/etc. are healthy
- service inventory loads

Remote verification:
- host reachable
- expected services reachable
- ingress path behaves as expected

### Step 5: confirm or rollback
If checks pass:
- control plane confirms candidate
- daemon cancels rollback timer
- generation becomes stable

If checks fail or timeout expires:
- daemon rolls back locally
- control plane records rolled-back state
- dashboard explains failure

---

## Deployment states

Suggested deployment state machine:

- `draft`
- `queued`
- `validating`
- `validation_failed`
- `building`
- `activating`
- `candidate`
- `verifying_local`
- `verifying_remote`
- `stable`
- `rollback_pending`
- `rolled_back`
- `failed`

The control plane should be the source of truth for displayed state, while the daemon is the source of truth for host-local activation/rollback facts.

---

## Health model

Health is split into local and remote layers.

### Local health checks on the host
Examples:
- generation switch succeeded
- `systemctl is-system-running`
- LAN interface/IP present
- upstream interface/IP/default route present
- nftables active
- dnsmasq healthy
- nginx healthy
- WireGuard healthy when enabled
- Home Assistant healthy when enabled
- MQTT healthy when enabled
- custom status services healthy

### Remote health checks from control plane
Examples:
- daemon still connected
- dashboard can retrieve status updates
- public services reachable if expected
- VPN/LAN exposure behaves as intended
- expected DNS/ingress path still works

### Service inventory checks
The daemon should also report a structured list of services, including:
- service name
- hostname
- access/exposure mode
- upstream target
- running status
- last health result

This inventory powers the Services and Topology views.

---

## Privacy modes

Users should be able to choose how much configuration visibility the control plane has.

### Mode A: Private config mode
- config remains in the user’s private repo or on the host
- you do not need plaintext config stored in the control plane
- dashboard operates primarily on metadata, inventory, versions, health, and deploy history
- daemon deploys commits/revisions locally

Suitable for privacy-sensitive users.

### Mode B: Managed config mode
- config can be stored or edited through the hosted system
- AI/backend may inspect plaintext config
- easier guided UX
- lower privacy boundary

Suitable for users who prioritize convenience.

### MVP recommendation
Start with support for:
- private user-owned repo mode
- dashboard uses host-reported metadata and deploy state
- AI/config inspection as opt-in, not mandatory

---

## AI and Skills/MCP

The dashboard is primary, but conversational management should still be supported.

### Dashboard role
The dashboard provides:
- visualization
- guided actions
- status and version history
- no-Nix operational workflow

### MCP/Skills role
Skills/MCP provide:
- automation surface for chat tools
- BYO UI support
- structured tool API for read/write operations

Suggested tool groups:
- read status and topology
- validate configuration
- list services
- list generations
- deploy candidate
- confirm candidate
- rollback
- explain failures

### AI provider flexibility
Users may:
- use your hosted AI backend
- bring their own UI and API key
- use Skills/MCP without your hosted chat layer

This enables both managed and BYO-AI usage without changing the underlying deploy system.

---

## Demo mode vs production mode

### Demo mode
Purpose:
- show the appliance management experience before a user installs NixOS on real hardware

Characteristics:
- hosted dashboard you operate
- sandbox tenant or demo tenant
- disposable VM or staged test host
- safe deploy/rollback shown live
- service topology visible

### Production mode
Purpose:
- manage a real customer-owned NixOS appliance

Characteristics:
- user tenant
- registered host daemon
- real deployment history
- real health checks
- privacy mode selection

The key product goal is for demo and production to feel nearly identical from the dashboard.

---

## Suggested data model

### Tenant
- id
- name
- mode: demo / production
- settings

### User
- id
- tenant_id
- role
- auth identity

### Host
- id
- tenant_id
- site_id
- hostname
- daemon version
- connection status
- current generation
- last stable generation
- registration status

### Service inventory item
- id
- host_id
- service name
- host/domain
- exposure mode
- upstream
- status
- last health result

### Deployment
- id
- tenant_id
- host_id
- requested revision or source
- risk classification
- state
- started_at
- finished_at
- rollback reason

### Generation
- id
- host_id
- nix generation number or revision mapping
- label/version name
- state
- activated_at
- confirmed_at

### Audit event
- id
- tenant_id
- actor type: user / AI / daemon / system
- action
- target
- timestamp

---

## Security and isolation requirements

- all daemon credentials must be host-scoped and tenant-scoped
- API auth must enforce tenant boundaries everywhere
- logs must not leak cross-tenant information
- AI context must be tenant-scoped
- secrets should never be casually exposed in the dashboard
- management actions should be auditable
- rollback actions should remain available even if remote orchestration is degraded

---

## Recommended implementation phases

### Phase 1: single-host safe management substrate
- host daemon
- local rollback manager
- local health checks
- generation tracking
- minimal dashboard showing health, services, and versions

### Phase 2: hosted dashboard MVP
- auth
- host list
- services view
- generations view
- build/deploy/rollback actions
- deployment timeline

### Phase 3: multi-tenant backend
- tenant model
- RBAC
- host registration flow
- tenant-scoped inventory/history

### Phase 4: privacy and BYO-AI modes
- private repo mode
- MCP/Skills integration
- optional user-provided API keys
- optional hosted AI backend

### Phase 5: advanced UX
- topology visualization
- guided workflows for common tasks
- risk classification and warnings
- expert mode with deeper Nix visibility

---

## Non-goals

This design does not assume:
- users will learn NixOS internals
- the dashboard will expose raw flake/module details by default
- the control plane must always store plaintext user config
- the hosted dashboard is the only possible UI

---

## Summary

The recommended architecture is:

- a **hosted multi-tenant dashboard** you operate
- a **stable daemon on each managed NixOS host**
- **candidate deploy + local auto-rollback** for safety
- **service inventory + topology visualization** for usability
- **dashboard-first UX** so users never need Nix knowledge
- **Skills/MCP compatibility** for BYO AI/chat workflows
- **privacy modes** so users can keep config private when desired

This creates a path from demo-friendly appliance management to full production use on customer-owned NixOS systems without requiring users to directly understand Nix deployment mechanics.
