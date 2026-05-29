# Headscale/Tailscale migration plan

## Status

Draft implementation plan for replacing the current WireGuard-only remote access path with a Headscale-controlled Tailscale tailnet. This is a parallel-cutover plan: WireGuard remains enabled and is the rollback path until an explicit later cutover is reviewed and deployed.

## Goals

- Add Headscale as a core/protected VPN control-plane option on `dawnstar`.
- Add an optional Tailscale client path that can run beside `wg0`.
- Keep existing public ingress and VPS forwarding on the current WireGuard address (`10.80.0.2`) during the first slices.
- Preserve `lan`, `lan+vpn`, and `public` publication semantics while dual VPN is tested.
- Keep all preauth/auth keys as runtime secret paths only; do not store secret values in the repo.

## Non-goals for the first slice

- No production enablement, deployment, restart, or cutover.
- No removal of WireGuard modules, peers, ports, secrets, or health checks.
- No switch of public edge forwarding away from `10.80.0.2`.
- No broad firewall rewrite beyond accepting multiple VPN CIDRs/interfaces.

## Proposed phases

### Phase 0: repository support only

1. Add a `homelab.headscale` module with conservative options:
   - `enable`
   - `publicHost`, `serverUrl`, and `baseDomain`
   - `stateDir`
   - `tailnetCidr`
   - `listenAddress` and `port`
   - nested `client.enable`, `client.interfaceName`, and optional `client.authKeyFile`
2. Wire the module into the homelab-services flake and root flake so hosts may import it.
3. Keep the module disabled by default.
4. Extend firewall options from one `vpnCidr`/implicit `wg0` pair to compatibility defaults plus optional `vpnCidrs`/`vpnInterfaces`.
5. Extend deployd VPN health unit derivation to include `headscale.service` and `tailscaled.service` only when their modules are enabled.

### Phase 1: lab/VM proof

1. Evaluate WireGuard-only config and prove existing `wg0`/`10.80.0.0/24` firewall behavior remains.
2. Evaluate a dual-VPN config and prove `tailscale0`/`100.64.0.0/10` rules are rendered.
3. Evaluate deployd config and prove the VPN profile includes `tailscaled.service` when the Tailscale client is enabled.
4. If runtime behavior is changed later, use the reusable test VM path before any Dawnstar deploy.

### Phase 2: Dawnstar parallel canary

Only after explicit operator approval:

1. Add metadata/request for a Headscale preauth key secret if the Dawnstar-local Tailscale client should auto-join.
2. Enable Headscale/Tailscale on Dawnstar while leaving WireGuard active.
3. Publish the Headscale HTTPS endpoint through existing ingress with a reviewed access policy.
4. Run deployd candidate deployment and verify `base`, `router`, `ingress`, `vpn`, and `services` health profiles.
5. Confirm only after the operator verifies remote access through both WireGuard and Tailscale.

### Phase 3: client migration

1. Enroll operator devices and service hosts into Headscale.
2. Verify DNS, LAN service access, and reverse-proxy access over the tailnet.
3. Keep WireGuard as rollback until Tailscale reachability is stable over multiple deploys.

### Phase 4: cutover and cleanup

Only after a reviewed cutover plan:

1. Move public edge forwarding and any VPN-specific publication assumptions from WireGuard addresses to the selected Tailscale path if still needed.
2. Remove or disable WireGuard peers/secrets/ports after an explicit rollback window.
3. Update docs and deployd health profiles to make Tailscale the primary VPN path.

## Safety and rollback

- WireGuard remains available throughout the parallel phase.
- The current `homelab.firewall.vpnCidr` option remains compatible.
- `homelab.firewall.vpnCidrs` and `homelab.firewall.vpnInterfaces` should default to the existing WireGuard CIDR/interface when configured.
- Runtime preauth keys are referenced by path only, for example `/run/secrets/headscale-preauth-key`; values must never be committed or pasted.
- Managed Dawnstar rollout must use `homelab-deployd deploy -> verify -> confirm/rollback`; do not use plain `nixos-rebuild switch` for production rollout.
