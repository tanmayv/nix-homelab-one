# Hardening TODO

Checklist for completing the AI/service-management hardening model.

## Goal

Keep AI able to manage:
- `homelab/ai-managed-module.nix`
- `homelab/ai-secrets.nix`

While protecting:
- `core/**`
- `hosts/**`
- `flake.nix`
- deployd/orchestration code
- router/firewall/wireguard/core networking
- encrypted secret payloads

---

## 1) Enforce file ownership and write boundaries

### Required
- [ ] Make protected repo files root-owned and non-writable by the AI user.
- [ ] Keep only AI-managed files writable by the AI user:
  - [ ] `homelab/ai-managed-module.nix`
  - [ ] `homelab/ai-secrets.nix`
- [ ] Make encrypted secrets root-owned only:
  - [ ] `secrets/trusted/**`
  - [ ] especially `secrets/trusted/ai/*.yaml`
- [ ] Make helper/core files root-owned only:
  - [ ] `core/interface.nix`
  - [ ] `core/secrets-interface.nix`
  - [ ] `flake.nix`
  - [ ] `hosts/**`
  - [ ] `flakes/homelab-orchestration/**`

### Suggested permissions
- AI-managed files: owner = AI user, mode `0644` or `0664`
- Protected config/code: owner = `root:root`, mode `0644`
- Secret files: owner = `root:root`, mode `0600`
- Secret helper scripts: owner = `root:root`, mode `0755`

### Verify
- [ ] Confirm AI process is **not running as root**.
- [ ] Confirm AI user cannot modify root-owned files.
- [ ] Confirm root can still update all files when needed.

---

## 2) Restrict AI tooling scope

### Required
- [ ] Configure the agent/tooling layer so normal AI write operations target only:
  - [ ] `homelab/ai-managed-module.nix`
  - [ ] `homelab/ai-secrets.nix`
- [ ] Require explicit root workflow / human approval for edits to:
  - [ ] `core/**`
  - [ ] `hosts/**`
  - [ ] `flake.nix`
  - [ ] `secrets/**`

### Nice to have
- [ ] Add a dedicated wrapper command for AI edits that refuses writes outside allowed files.
- [ ] Add pre-commit/CI validation for forbidden modified paths in AI-generated changes.

---

## 3) Secret-handling hardening

### Required
- [ ] Ensure AI never gets access to `SOPS_AGE_KEY_FILE`.
- [ ] Ensure AI cannot run `sops -d` on secret files.
- [ ] Keep encrypted app secrets split one-file-per-app under `secrets/trusted/ai/`.
- [ ] Use `scripts/fulfill-ai-secret.sh` only from trusted/root context.

### Follow-up improvements
- [ ] Validate secret request names/paths against a stricter policy.
- [ ] Add a check that AI-requested secret paths must live under `/run/secrets/`.
- [ ] Add a check that restart/reload units referenced by AI secrets actually exist.
- [ ] Add a check that AI-managed files do not contain obvious plaintext secrets.

---

## 4) Add CI / validation checks

### Recommended checks
- [ ] Fail CI if `homelab/ai-managed-module.nix` modifies forbidden namespaces such as:
  - [ ] `networking.*`
  - [ ] `homelab.firewall.*`
  - [ ] `homelab.router.*`
  - [ ] `homelab.wireguard.*`
  - [ ] `homelab.deployd.*`
- [ ] Fail CI if `homelab/ai-secrets.nix` contains anything except secret metadata requests.
- [ ] Fail CI if protected files are modified in an AI-only workflow.
- [ ] Fail CI if plaintext secret-like strings are detected in AI-managed files.

### Optional implementation ideas
- [ ] Add a repo script like `scripts/check-ai-boundaries.sh`.
- [ ] Add a lightweight grep/lint rule set first; evolve to Nix-aware validation later.

---

## 5) Document operator workflow

### Required docs to add/update
- [ ] Document how AI is expected to add a new service.
- [ ] Document how AI requests a new secret.
- [ ] Document how root fulfills a requested secret.
- [ ] Document rollback/deploy expectations: only deployd-managed deploys have rollback semantics.
- [ ] Document which files are AI-writable vs root-only.

### Suggested operator workflow
1. AI updates `homelab/ai-managed-module.nix` and/or `homelab/ai-secrets.nix`
2. Human/root reviews diff
3. Human/root fulfills any pending secrets
4. Run `nix flake check`
5. Deploy via `homelab-deployd`
6. Confirm candidate after health passes

---

## 6) Optional runtime isolation improvements

- [ ] Run the AI agent under a dedicated Unix user.
- [ ] Put the repo behind a group/ACL model instead of broad user write access.
- [ ] Consider a split working tree or generated file workflow for AI-managed config.
- [ ] Consider mounting protected areas read-only for the AI execution environment.

---

## 7) Current status summary

Implemented:
- [x] Core guardrail module for deployd + AI firewall inputs
- [x] AI-managed service/package module
- [x] AI-managed secret request metadata
- [x] Root-side secret fulfillment helper
- [x] One-secret-file-per-app layout for AI-requested secrets

Still needed to complete hardening:
- [ ] OS-level file permission enforcement
- [ ] AI tooling write-scope enforcement
- [ ] CI/path validation
- [ ] plaintext secret detection
- [ ] operator workflow documentation
