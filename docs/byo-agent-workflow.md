# BYO AI Agent Workflow

## Goal

Let users bring their own AI agent and work on the homelab config **without running the agent on `dawnstar`**.

Priorities:
1. fast AI feedback loop
2. safe validation before deploy
3. host-local rollback remains authoritative
4. AI can inspect status/logs remotely
5. plaintext secrets never leave trusted/root workflows

---

## High-level model

Split the system into 3 planes.

### 1) Authoring plane
Where the user AI runs:
- laptop
- cloud IDE
- dev container
- MCP client/server workspace

The AI edits only:
- `homelab/ai-managed-module.nix`
- `homelab/ai-secrets.nix`

### 2) Validation/control plane
A remote-accessible workspace or service that:
- exposes allowed files to the AI
- runs `nix flake check`
- runs AI-boundary validation
- builds diffs
- can request deployments
- can fetch deploy/log/health status

### 3) Execution plane
The actual host (`dawnstar`):
- runs `homelab-deployd`
- performs host-local build/switch/rollback
- owns real secrets and decryption
- remains safe even if the remote AI/control plane disappears

---

## Source of truth

Use git as the source of truth.

Recommended flow:
1. AI edits a repo checkout in the authoring plane
2. validation runs there first
3. changes are committed/pushed or uploaded as a revision bundle
4. `dawnstar` deploys that revision via `homelab-deployd`
5. AI reads back deploy status/logs/health remotely

This keeps AI off the host while preserving a tight loop.

---

## Allowed write surface for AI

AI-writable files:
- `homelab/ai-managed-module.nix`
- `homelab/ai-secrets.nix`

Root/core-owned files:
- `core/**`
- `hosts/**`
- `flake.nix`
- `flakes/homelab-orchestration/**`
- `secrets/**`

The validation layer should reject deploy requests if protected files changed in an AI-only workflow.

---

## Fast feedback loop

### Loop A: config authoring
1. AI reads current AI-managed files
2. AI edits allowed files
3. AI runs:
   - `nix flake check`
   - `scripts/check-ai-boundaries.sh` (to be added)
4. AI reviews evaluation/build errors
5. AI iterates

### Loop B: deploy + observe
1. AI requests deploy for a validated revision
2. control plane asks `dawnstar` to deploy via `homelab-deployd`
3. AI polls:
   - deploy status
   - healthcheck result
   - journal excerpts
4. AI either:
   - requests confirm after health passes
   - or lets deployd auto-rollback
5. AI inspects outcome/logs and iterates remotely

---

## Remote deployment workflow

### Recommended deploy sequence
1. Validate repo remotely
2. Produce immutable revision identifier:
   - git commit SHA preferred
3. Make revision available to `dawnstar`
4. Trigger deploy:
   - `homelab-deployd request --action deploy ...`
5. Poll status
6. Confirm if healthy

### Important rule
Do **not** expose raw host shell/root access to arbitrary AI agents.

Instead expose a small deployment broker that can:
- deploy an approved revision
- fetch status
- fetch health
- fetch logs
- confirm or rollback

---

## Secret workflow

AI can request a secret in:
- `homelab/ai-secrets.nix`

Root/operator fulfills it with:
- `scripts/fulfill-ai-secret.sh <secret-name>`

AI can see:
- that a secret is pending
- the target path/unit ownership metadata

AI cannot see:
- plaintext secret values
- age keys
- decrypted SOPS payloads

---

## Recommended remote status surface

Expose these operations to remote AI:

### Read config/workspace
- read AI-managed files
- list changed files
- show diff
- run validation commands

### Read deployment state
- deployd status
- healthcheck status
- active generation
- candidate/stable generation
- rollback reason

### Read logs
- recent `homelab-deployd` journal
- relevant unit journals for AI-managed services
- deployment record JSON

### Mutating actions
- apply AI-managed file edits
- request deploy of approved revision
- confirm deployment
- request manual rollback

---

## Revision transport options

### Option A: git pull on host
Host deploys directly from a git remote/revision.

Pros:
- simple mental model
- easy audit trail

Cons:
- host needs repo access

### Option B: CI artifact/bundle
Validation plane sends a tarball or pinned checkout to host.

Pros:
- host does not need git push credentials
- tighter broker control

Cons:
- slightly more moving parts

### Recommendation
Prefer **git revision + brokered deploy** first.

---

## Suggested phased rollout

### Phase 1
- remote repo workspace
- AI edits allowed files only
- validation remote
- deployment triggered through broker/SSH wrapper
- status/log polling remote

### Phase 2
- MCP server for structured capabilities
- richer deploy log streaming
- pending secret request UI
- approval workflow

### Phase 3
- hosted dashboard/control plane
- multi-user auth
- per-host audit history
- policy enforcement + review gates

---

## Non-goals

This workflow should not require:
- running the AI agent on `dawnstar`
- giving the AI root SSH
- giving the AI secret decryption keys
- moving rollback authority off-host

---

## Minimal implementation plan

1. add AI-boundary validation script
2. expose repo workspace over MCP
3. add deployment broker command/API
4. add remote status/log endpoints
5. document operator approval + secret fulfillment flow
