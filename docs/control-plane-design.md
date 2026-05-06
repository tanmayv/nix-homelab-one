# Homelab Control Plane Design

## Goal

Provide a core, host-local web service that serves as:
- a non-AI operator dashboard
- a bootstrap/setup interface
- a read-only observability surface for services, DHCP leases, DNS, and deploy state
- a write path for core secrets and selected core configuration

This service must be **core-owned**, not AI-managed.

---

## Why this is core-owned

The control plane will manage or expose metadata for:
- domain name
- Cloudflare credentials
- SSH keys
- secret fulfillment state
- deployd actions/status
- service publication
- DHCP leases
- LAN DNS records

These are security-sensitive and should remain outside:
- `homelab/ai-managed-module.nix`
- `homelab/ai-secrets.nix`

---

## Design principles

1. **Host-local authority**
   - deploy/switch/rollback remain local to the host
   - secrets are written locally by trusted/root-owned logic

2. **No plaintext secret reads**
   - the API may accept secret values on write
   - the API must never return plaintext secret values afterward

3. **Structured writes only**
   - no arbitrary file editing or shell from the UI
   - only typed operations mapped to specific config/secret files

4. **Read-only observability first**
   - initial MVP should prioritize visibility and deploy feedback
   - write paths can be added incrementally

5. **Safe remote exposure later**
   - start on `127.0.0.1`
   - publish behind nginx/auth after the API is stable

---

## Scope

## Phase 1: MVP

### Read-only APIs
- current service catalog
- systemd status for selected services
- DHCP leases
- LAN DNS records
- deployd status
- deployd health
- recent deployd logs
- pending AI secret requests

### Initial write APIs
- submit domain name
- submit Cloudflare token
- submit SSH public key(s)
- trigger deployd deploy/confirm/rollback

### Out of scope for MVP
- full service creation UI
- full router/firewall config editor
- arbitrary secret readback
- arbitrary host shell access

---

## Architecture

### Runtime placement
A systemd service on the managed host:
- `homelab-control-plane.service`

Initial bind:
- `127.0.0.1:<port>`

Optional later exposure:
- reverse-proxied via existing ingress
- protected by strong auth

### Proposed files
- `core/control-plane.nix`
- `core/control-plane.py`
- `docs/control-plane-design.md`

Optional later:
- `homelab/user-managed.nix`
- `core/bootstrap-interface.nix`

---

## Data sources

### Config-derived data
- `homelab.services.*`
- `homelab.serviceRegistry.*`
- `homelab.router.domain`
- selected host metadata

### Runtime-derived data
- `/var/lib/dnsmasq/dnsmasq.leases`
- deployd state JSON / socket API
- journald logs
- selected `systemctl is-active` results

### Secret metadata
- `homelab/ai-secrets.nix`
- evaluated `homelab.aiSecrets.pending`
- presence/absence of encrypted files under `secrets/trusted/ai/`

---

## API design

## Read-only endpoints

### `GET /api/status`
Returns:
- hostname
- domain
- control-plane version
- deployd enabled
- summary counts for services/leases/dns

### `GET /api/services`
Returns:
- published hosts
- upstreams
- access class
- systemd status when applicable

### `GET /api/leases`
Returns parsed dnsmasq leases.

### `GET /api/dns`
Returns LAN DNS records derived from service registry/router config.

### `GET /api/deployd/status`
Returns deployd status JSON.

### `GET /api/deployd/health`
Returns deployd healthcheck JSON.

### `GET /api/logs?unit=<unit>&lines=<n>`
Returns journal excerpts for allowed units.

### `GET /api/secrets/pending`
Returns pending AI secret requests and whether backing encrypted files exist.

---

## Write endpoints

### `POST /api/setup/domain`
Purpose:
- update desired domain value in a controlled core-managed config location

Input:
```json
{ "domain": "mundus.in" }
```

Notes:
- should validate fqdn/zone format
- should write to a dedicated user/core config file, not arbitrary host files

### `POST /api/setup/cloudflare-token`
Purpose:
- accept a Cloudflare API token
- store it into the root-managed SOPS secret path

Input:
```json
{ "token": "..." }
```

Notes:
- write-only
- response must not echo secret value

### `POST /api/setup/ssh-key`
Purpose:
- add an SSH public key to a controlled list

Input:
```json
{ "user": "tanmay", "publicKey": "ssh-ed25519 AAAA..." }
```

Notes:
- must validate key format
- should write to a structured config file, not directly mutate arbitrary files

### `POST /api/deployd/deploy`
Triggers deployd deploy.

### `POST /api/deployd/confirm`
Confirms a candidate deployment.

### `POST /api/deployd/rollback`
Requests rollback.

---

## Configuration write strategy

Do not let the control plane rewrite `hosts/dawnstar/default.nix` directly.

Instead introduce small structured config files for core-managed mutable state.

Recommended future files:
- `core/runtime-config.nix`
- `core/bootstrap-secrets.nix`
- `core/ssh-keys.nix`

The control plane writes only those structured files.

That keeps the rest of the host config declarative and reviewable.

---

## Secret handling model

### Core secrets
Store in root-managed encrypted files, ideally split by concern:
- `secrets/trusted/cloudflare.yaml`
- `secrets/trusted/ssh.yaml`
- `secrets/trusted/bootstrap.yaml`

### App secrets
Continue using one-file-per-app under:
- `secrets/trusted/ai/<app>.yaml`

### API rules
- can accept secret writes
- can report metadata only
- can never return plaintext secret contents

---

## Auth model

### MVP
- bind to localhost only
- no remote exposure yet
- intended for local reverse-proxying or admin tunnel only

### Later
- publish through nginx
- require explicit admin authentication
- add CSRF/session hardening
- add audit log for all write/deploy operations

---

## Fast feedback loop considerations

The control plane should complement the remote AI loop.

### For non-AI users
- view status
- update bootstrap secrets/config
- request deploy
- inspect logs

### For remote AI tooling
- same API can be consumed by a broker/MCP bridge
- especially useful for:
  - deploy state
  - recent logs
  - pending secrets
  - DNS/lease/service inventory

---

## MVP implementation plan

### Step 1
- add `core/control-plane.nix`
- add `core/control-plane.py`
- local-only HTTP service
- implement read-only endpoints first

### Step 2
- add deployd action endpoints
- add allowed-unit log endpoint

### Step 3
- add write-only secret endpoints for bootstrap/core secrets
- add structured writable config files for domain and SSH keys

### Step 4
- publish behind nginx with auth
- add UI layer

---

## Initial endpoint allowlist

Safe to implement first:
- `GET /api/status`
- `GET /api/services`
- `GET /api/leases`
- `GET /api/dns`
- `GET /api/deployd/status`
- `GET /api/deployd/health`
- `GET /api/secrets/pending`
- `GET /api/logs`
- `POST /api/deployd/deploy`
- `POST /api/deployd/confirm`
- `POST /api/deployd/rollback`

---

## Non-goals

The control plane should not become:
- a generic remote shell
- a plaintext secret browser
- a replacement for deployd rollback logic
- an unrestricted Nix editor

---

## Recommendation

Implement the control plane as a **core module with a small typed HTTP API**, starting with observability and deploy actions, then add structured setup/secret workflows behind the same service.
