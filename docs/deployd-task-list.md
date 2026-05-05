# homelab-deployd Task List

This task list accompanies [homelab-deployd Design](./deployd-design.md) and supports the broader control-plane docs:

- [Managed Control Plane Architecture for Dawnstar](./managed-control-plane-architecture.md)
- [Multi-Tenant Dashboard + Control Plane Design](./multitenant-dashboard-control-plane.md)
- [homelab-deployd Socket API](./deployd-socket-api.md)
- [deployd VM Test Flow](./deployd-vm-test.md)

## Phase 0 — design approval

- [ ] Review daemon scope boundaries
  - daemon only handles build/switch/health/confirm/rollback
  - no config editing, no dashboard logic, no multi-tenant logic
- [ ] Approve candidate-first deployment lifecycle
- [ ] Approve systemd timer-based rollback design
- [ ] Approve initial implementation language (recommended: Python)
- [ ] Approve initial control surface (recommended: local CLI + Unix socket later)

---

## Phase 1 — orchestration flake scaffolding

- [ ] Create `flakes/homelab-orchestration/flake.nix`
- [ ] Export placeholder outputs:
  - `nixosModules.deployd`
  - `packages.deployd`
  - `packages.healthcheck`
  - `packages.rollback-helper`
- [ ] Wire root `flake.nix` to consume `homelab-orchestration`
- [ ] Keep orchestration separate from `flakes/homelab-services`

Relevant design notes:
- orchestration layer must remain separate from routing/service modules
- deploy daemon should be reusable by future appliances/control planes

---

## Phase 2 — state model and on-disk layout

- [ ] Define `state.json` schema
- [ ] Define per-deployment record schema in `deployments/<id>.json`
- [ ] Define lock file behavior
- [ ] Define rollback payload format
- [ ] Define log file layout
- [ ] Document state transitions and recovery logic after reboot/restart

Minimum information to persist:
- active deployment id
- stable generation number/path
- previous stable generation path
- candidate generation number/path
- rollback deadline
- deployment status

---

## Phase 3 — command contract

- [ ] Define CLI commands:
  - `deploy`
  - `status`
  - `confirm`
  - `rollback`
  - `healthcheck`
  - `list-generations`
- [ ] Define command arguments
- [ ] Define machine-readable output format (recommended: JSON)
- [ ] Define exit code semantics
- [ ] Define idempotency expectations

Important questions:
- should `confirm` require explicit deployment id?
- should `rollback` only rollback active candidate or also allow target generation selection later?

---

## Phase 4 — rollback systemd model

- [ ] Define `homelab-deployd.service`
- [ ] Define `homelab-rollback@.timer`
- [ ] Define `homelab-rollback@.service`
- [ ] Define how timer instances are named from deployment ids
- [ ] Define how rollback service reads state safely
- [ ] Define how rollback service verifies candidate is still unconfirmed before reverting

Critical requirement:
- rollback timer must be armed **before** `switch`

---

## Phase 5 — health-check framework

- [ ] Implement base health profile
- [ ] Implement router profile for `dawnstar`
- [ ] Implement ingress profile
- [ ] Implement VPN profile
- [ ] Define optional service profile hooks
- [ ] Define structured JSON output from health checks
- [ ] Define retry/polling policy during candidate verification

Minimum `dawnstar` checks:
- `systemctl is-system-running`
- LAN bridge exists
- LAN IP exists
- upstream IP exists
- default route exists
- nftables active
- dnsmasq active
- nginx active when expected

Optional service checks:
- Home Assistant
- Mosquitto
- ttyd
- status page

---

## Phase 6 — daemon MVP implementation

- [ ] Implement deployment lock
- [ ] Implement build step
- [ ] Implement pre-switch rollback arming
- [ ] Implement switch step
- [ ] Implement candidate state persistence
- [ ] Implement verification loop
- [ ] Implement explicit confirm flow
- [ ] Implement immediate rollback on hard local health failure
- [ ] Implement state reload on daemon startup

Recommended order:
1. state handling
2. build/switch wrappers
3. rollback arming
4. health verification
5. confirm/rollback commands

---

## Phase 7 — NixOS module

- [ ] Implement `homelab.deployd.enable`
- [ ] Implement options for:
  - `stateDir`
  - `socketPath`
  - `confirmationTimeout`
  - `autoConfirm`
  - `allowedFlakePaths`
  - `healthProfiles`
  - `extraHealthCommands`
- [ ] Install daemon package
- [ ] Install rollback helper package
- [ ] Install healthcheck helper package
- [ ] Create systemd units and tmpfiles rules
- [ ] Expose any admin CLI wrappers if useful

---

## Phase 8 — host integration

- [ ] Add deployd module to a test host first
- [ ] Decide whether initial target is `dawnstar` only or a disposable VM
- [ ] Configure `dawnstar` health profiles
- [ ] Ensure stable allowed flake path configuration
- [ ] Ensure no coupling to dashboard or external control plane yet

Recommendation:
- first validate on a disposable VM or non-critical host profile
- then enable on `dawnstar`

---

## Phase 9 — failure testing

- [ ] Test build failure path
- [ ] Test switch failure path
- [ ] Test daemon crash after timer arm
- [ ] Test daemon restart during active candidate
- [ ] Test health-check-triggered rollback
- [ ] Test confirmation success path
- [ ] Test timeout rollback path
- [ ] Test repeated confirm / repeated rollback idempotency

Success criteria:
- no failed candidate remains stable accidentally
- rollback works without remote connectivity
- state remains understandable after crash/reboot

---

## Phase 10 — future control-plane readiness

- [x] Add stable JSON status output intended for dashboards/MCP
- [x] Define future Unix socket API schema
- [ ] Define future auth boundary for local callers
- [ ] Define how an external agent/dashboard will map deployment ids to UI-visible versions
- [x] Add reconcile/recover command for boot/crash recovery

This phase should prepare the daemon for:
- hosted dashboard integration
- MCP/Skills integration
- external orchestration daemon later

---

## Decisions to make before implementation starts

- [ ] Python vs another implementation language
- [ ] CLI-only MVP vs immediate Unix socket support
- [ ] explicit confirmation only vs optional auto-confirm mode
- [ ] allowed flake path whitelist format
- [ ] minimum required `dawnstar` health checks
- [x] whether to test first on VM before touching real host

---

## Suggested immediate next actions

1. Approve `docs/deployd-design.md`
2. Decide the MVP interface:
   - CLI only
   - or CLI + local socket
3. Decide the MVP target:
   - disposable VM
   - or `dawnstar`
4. Create `flakes/homelab-orchestration`
5. Implement state model + rollback helper first
