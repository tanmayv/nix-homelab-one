# Headscale/Tailscale migration plan

## Status

Draft implementation plan for replacing the current WireGuard-only remote access path with a Headscale-controlled Tailscale tailnet. This is a parallel-cutover plan: WireGuard remains enabled and is the rollback path until an explicit later cutover is reviewed and deployed.

## Goals

- Add Headscale as a core/protected VPN control-plane option, with `vps` as the recommended/default coordination-server host.
- Add an optional Tailscale client path for `dawnstar` that can run beside `wg0` and later advertise selected LAN routes after review.
- Keep existing public ingress and VPS forwarding on the current WireGuard address (`10.80.0.2`) during the first slices.
- Preserve `lan`, `lan+vpn`, and `public` publication semantics while dual VPN is tested.
- Keep all preauth/auth keys as runtime secret paths only; do not store secret values in the repo.

## Non-goals for the first slice

- No production enablement, deployment, restart, or cutover.
- No removal of WireGuard modules, peers, ports, secrets, or health checks.
- No switch of public edge forwarding away from `10.80.0.2`.
- No broad firewall rewrite beyond accepting multiple VPN CIDRs/interfaces.

## Simple-first publication model

The current `vps` edge gateway uses nginx stream forwarding for public TCP `80` and `443` to `dawnstar` over WireGuard (`10.80.0.2`). For the first Headscale canary, keep that path untouched.

Chosen simple-first approach:

- Run the Headscale coordination server on `vps`.
- Publish it on a temporary dedicated TLS port such as `8443`, yielding a login server URL like `https://headscale.mundus.in:8443`.
- Use `homelab.headscale.publication.mode = "dedicated-tls-port"` with `publication.dedicatedTlsPort = 8443` for the first reviewed canary.
- Terminate TLS in local nginx on `vps` using DNS-01 ACME, then proxy to Headscale on loopback. Keep the raw Headscale HTTP port closed.
- Keep `homelab.headscale.openFirewall = false`; only `homelab.headscale.publication.openFirewall` should open the dedicated TLS port after review.

Tradeoffs:

- Dedicated port is simplest and avoids modifying the existing `80`/`443` stream forwarder, but clients must use a login server URL with a port and an operator must approve/firewall the additional public port. Cloudflare for this hostname should remain DNS-only unless Cloudflare proxy behavior for the chosen port is explicitly reviewed.
- SNI stream routing on `443` is cleaner for clients, but it is a harder later slice because it must preserve existing public HTTPS forwarding while splitting `headscale.<domain>` to local Headscale.
- A full hardened design should also cover ACME/certificate ownership, VPS secret fulfillment, rate limits/logging, and reviewed access policy.

Deferred hardening:

- SNI-based `443` routing for `headscale.mundus.in`.
- VPS secret materialization/fulfillment for any server-side credentials.
- Tailnet route advertisement policy from `dawnstar` to LAN.
- Tight firewall/audit rules for any public Headscale endpoint.

## Proposed phases

### Phase 0: repository support only

1. Add a `homelab.headscale` module with conservative options:
   - `enable`
   - `publicHost`, `serverUrl`, `publication.mode`, `publication.dedicatedTlsPort`, and `baseDomain`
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

### Phase 2: VPS Headscale server canary

Only after explicit operator approval:

1. Enable the Headscale coordination server on `vps` while leaving the existing WireGuard hub/forwarding active.
2. Publish `https://headscale.mundus.in:8443` through local VPS nginx with DNS-01 ACME and a narrow firewall opening for TCP `8443` only. Do not expose the raw Headscale HTTP port.
3. Keep Cloudflare/DDNS for `headscale.mundus.in` DNS-only for the simple canary unless proxy support for port `8443` is explicitly reviewed.
4. After deployment, the operator creates a Headscale user and preauth key locally on `vps`; do not paste the key into chat or git.
5. Do not enable the Dawnstar Tailscale client in this phase.

Example post-deploy operator flow on `vps` (no secret values in git/chat):

```bash
sudo headscale users create tanmay
sudo headscale preauthkeys create --user tanmay --reusable --expiration 24h
```

### Phase 3: Dawnstar client canary

Only after the VPS Headscale server is verified:

1. Add/verify metadata-only secret requests for any unattended Tailscale client preauth keys. The current `homelab/ai-secrets.nix` flow is Dawnstar-oriented; a VPS secret fulfillment path still needs a reviewed design before storing VPS-specific runtime secret metadata there.
2. Enable the Tailscale client on `dawnstar` while leaving WireGuard active; route advertisement must be reviewed separately before exposing LAN routes over the tailnet.
3. Run candidate deployment(s) through the managed deploy flow for affected hosts and verify relevant health profiles.
4. Confirm only after the operator verifies remote access through both WireGuard and Tailscale.

### Phase 4: client migration

1. Enroll operator devices and service hosts into Headscale.
2. Verify DNS, LAN service access, and reverse-proxy access over the tailnet.
3. Keep WireGuard as rollback until Tailscale reachability is stable over multiple deploys.

### Phase 5: cutover and cleanup

Only after a reviewed cutover plan:

1. Move public edge forwarding and any VPN-specific publication assumptions from WireGuard addresses to the selected Tailscale path if still needed.
2. Remove or disable WireGuard peers/secrets/ports after an explicit rollback window.
3. Update docs and deployd health profiles to make Tailscale the primary VPN path.

## Safety and rollback

- WireGuard remains available throughout the parallel phase.
- The current `homelab.firewall.vpnCidr` option remains compatible.
- `homelab.firewall.vpnCidrs` and `homelab.firewall.vpnInterfaces` should default to the existing WireGuard CIDR/interface when configured.
- Runtime preauth keys are referenced by path only, for example `/run/secrets/headscale-dawnstar-preauth-key`; values must never be committed or pasted.
- Headscale server placement should default to `vps`; `dawnstar` should initially be a Tailscale client/route-advertiser candidate, not the primary coordination server.
- Managed Dawnstar rollout must use `homelab-deployd deploy -> verify -> confirm/rollback`; do not use plain `nixos-rebuild switch` for production rollout.
