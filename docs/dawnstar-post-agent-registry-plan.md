# Dawnstar post-agent-registry canary plan

This is the no-runtime-change follow-up plan after `agent-registry-canary` enablement is prepared in git and awaiting reviewer/operator deploy validation.

## Current stop point

Prepared, but not deployed:
- `agent-registry-canary`
- commit: `1db83a6`

Until reviewer/operator validation happens on `dawnstar`:
- do not add more host-facing enablement
- do not change additional runtime behavior on `dawnstar`
- only do docs/planning slices in parallel

## Next planned slices after agent-registry canary validation

### 1. `nfc-music-proxy-canary` enablement

Goal:
- enable the real secreted canary on `dawnstar` without disturbing the current hand-written `nfc-music-proxy`

Keep:
- existing handwritten `nfc-music-proxy.service`
- existing hostname `nfc-player.mundus.in`

Canary shape:
- instance: `nfc-music-proxy-canary`
- hostname: `nfc-player-canary.mundus.in`
- port: `18090`
- unit: `extension-nfc-music-proxy-canary-app.service`

Secret handling:
- `music-assistant-token` reused as the existing concrete secret
- in the same host-prep/enablement slice, add a canary-specific alias request so `nfc-music-proxy-canary-token` is bootstrapped from the already-present trusted `nfc-music-proxy` SOPS secret by materializing the same `proxy_token` key to a second runtime path (`/run/secrets/nfc-music-proxy-canary-token`)
- this avoids asking any agent to reveal or paste token plaintext and avoids materializing the unused canary runtime path earlier than needed
- use `dawnstar/nix-expert` only for metadata/info or write-only secret fulfillment when needed
- do not ask `dawnstar/nix-expert` to deploy, restart, inspect repo checkout, or switch configs

Validation expectations before confirm:
- candidate deploy succeeds through `homelab-deployd`
- pending/fulfilled secret state visible as expected
- service starts only after required secret exists
- `/health` succeeds on canary
- current handwritten nfc service remains healthy and unchanged
- raw canary port exposure stays intentionally controlled

### 2. `wellness-canary` with minimal DB strategy

Goal:
- migrate the wellness app incrementally, not rewrite the whole platform first

First-pass strategy:
- keep PostgreSQL provisioning / DB ownership core-managed
- migrate only the extension-friendly surface first:
  - app runtime
  - publish metadata
  - health metadata
  - backup metadata
  - secret metadata
- avoid disruptive changes to the current production wellness path

Canary direction:
- separate canary hostname
- isolated canary state
- explicit DB dependency notes in the pack/IR plan

### 3. Dawnstar canary deploy readiness cleanup

After `agent-registry-canary`, `nfc-music-proxy-canary`, and `wellness-canary` are proven:
- tighten the deploy checklist into the normal canary workflow
- keep deployd as the only supported deploy path
- define exact reviewer/operator validation before confirm
- keep secret fulfillment write-only / metadata-only where applicable
- reduce prototype-only caveats that block routine host deployment

## Reviewer/operator workflow target

1. local preflight build/checks
2. reviewer fast validation
3. `homelab-deployd request --action deploy ...`
4. verify canary locally on host
5. `confirm` if healthy, otherwise `rollback`

No plain `nixos-rebuild switch` for managed canary rollout.
