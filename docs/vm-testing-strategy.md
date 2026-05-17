# VM Testing Strategy

## Goal

Provide a fast, practical testing ladder for the homelab platform so development can start immediately without waiting for full router/public-edge simulation.

The testing strategy is intentionally phased:
- start with a small disposable VM that validates the deploy substrate
- automate that VM in flake checks
- add failure-injection and broker/API tests next
- defer full `vps` + `dawnstar` topology until the deploy/control-plane path is stable

---

## Principles

1. Test the smallest useful thing first.
2. Validate deployd and rollback substrate before full topology.
3. Keep fast checks CI-friendly and deterministic.
4. Use structured APIs and bounded interfaces in assertions where possible.
5. Reserve destructive and topology-heavy scenarios for manual/staging layers.

---

## Test layers

## Layer 1: single deployd VM smoke

Primary target:
- `hosts/deployd-vm`

Purpose:
- validate the deploy substrate, not full `dawnstar` router behavior

This layer should prove:
- VM boots successfully
- `homelab-deployd.service` starts
- `nginx.service` starts
- demo HTTP endpoint responds
- `status`, `healthcheck`, and `list-generations` commands work
- health output is machine-readable
- deployd state files exist in expected locations

This is the first layer to keep healthy while development proceeds.

---

## Layer 2: single VM failure-injection and rollback

Purpose:
- validate candidate/confirm/timeout/reconcile behavior once VM self-switch behavior is reliable enough

Target scenarios:
- deploy candidate and do not confirm -> rollback on timeout
- daemon restart during candidate -> reconcile preserves or rolls back safely
- stale confirm rejected
- nginx failure under required ingress profile -> rollback
- substrate failures (state dir, timer, previous stable path) fail safe

This layer may start as manual/staging if self-switch semantics remain flaky in the ephemeral VM.

---

## Layer 3: broker/control-plane API tests

Purpose:
- validate the AI-facing control path without SSH-based assumptions

Scope:
- inventory/status APIs
- deploy status/health APIs
- bounded log access
- token scope enforcement
- instance proposal/validation flow

Test pattern:
- the test harness may use root internally to set up fixtures or inject failures
- product-path assertions should use the same structured API boundary the AI will use

Examples:
- inventory token cannot read logs
- extension log token cannot read core logs
- AI token cannot approve source or fulfill secret
- arbitrary log/unit/path requests rejected

---

## Layer 4: two-VM topology smoke

Purpose:
- validate the split between `vps` and `dawnstar`
- exercise broker/managed-host relationships at a topology level

Recommended later sequence:
1. `vps` VM + `dawnstar` VM on a private virtual network
2. host/test-driver as fake broker if needed
3. optional/mocked WireGuard first
4. stricter WireGuard + forwarding later

This layer is useful, but should not block v1 development.

---

## What is in scope now

Ready ASAP for development:
- flake check for a single automated `deployd-basic` VM smoke test
- manual `./scripts/run-deployd-vm.sh` flow for exploratory testing
- docs clarifying what the VM is and is not proving

Next after that:
- automated rollback/failure tests
- broker/API auth tests
- extension IR/config validation tests

---

## Fast / CI-friendly checks

Recommended always-on checks:
- `nix flake check`
- AI boundary / policy scripts
- single VM deployd basic smoke test
- helper/API unit tests as they appear

Fast checks should avoid dependence on:
- real external network
- real Cloudflare
- real secrets
- real VPN peers
- public internet reachability

---

## Medium / optional CI checks

Recommended as the implementation matures:
- single VM deploy timeout/rollback tests
- failure-injection for nginx, deployd reconcile, and substrate errors
- extension IR/schema lowering tests
- broker auth/scope tests if practical in the NixOS test driver

---

## Manual / staging checks

Recommended manual or opt-in tests:
- `./scripts/run-deployd-vm.sh`
- `./scripts/run-deployd-vm-gui.sh` (local-only graphical demo path)
- destructive fault injection in the VM
- broker/MCP exploratory testing
- two-VM `vps` + `dawnstar` topology
- anything involving real Cloudflare/public DNS behavior

---

## Immediate artifacts

The repo should have:
- `docs/vm-testing-strategy.md`
- `tests/deployd-basic.nix`
- flake check wiring for `deployd-basic`

Likely next additions:
- `tests/deployd-rollback-state.nix` for rollback-helper/state transition coverage only
- a later timer-path rollback test that exercises `deploy -> awaiting_confirmation -> timeout -> rollback` without full nested rebuilds
- broker/API auth tests

---

## Current recommendation

Treat the automated single-VM smoke test as the minimum ready-to-develop baseline.

The rollback-state test is a useful companion canary, but it only validates rollback-helper state persistence and record writing. It does not prove real nested NixOS build/switch behavior or systemd timer expiry yet.

A later fake-build timer test can validate the deployd request/timer/rollback path without proving real nested NixOS candidate build/switch closure behavior.

If that check stays green, development on:
- control-plane APIs
- MCP tools
- instance config handling
- extension pack schemas

can proceed in parallel while rollback and topology testing are expanded incrementally.
