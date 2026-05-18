# Dawnstar canary deploy checklist

Use this for the first real extension-backed canaries on `dawnstar`.

## Rules

- Deploy through `homelab-deployd` only.
- Do **not** use plain `nixos-rebuild switch` for canary rollout.
- Do **not** ask `dawnstar/nix-expert` to deploy, restart, switch, or inspect this repo checkout.
- For secreted canaries later, use `dawnstar/nix-expert` only for metadata-only, write-only secret fulfillment.

## First canary

Current first canary target:
- `agent-registry-canary`

Why first:
- no runtime secret fulfillment
- separate hostname and port
- lower operational risk than `nfc-music-proxy-canary`

Current host-local enablement file:
- `hosts/dawnstar/migrations/extensions-canary.nix`

## Important safety note

`agent-registry` binds `0.0.0.0` internally and auth is disabled for the canary.

So:
- do **not** open raw port `18091` in AI firewall or extra firewall rules
- keep access LAN-only
- use the normal homelab reverse-proxy path for operator access

The migration module has assertions to fail evaluation if `18091` is opened via:
- `homelab.aiFirewall.lanTcpPorts`
- `homelab.aiFirewall.vpnTcpPorts`
- `homelab.firewall.extraLanTcpPorts`
- `homelab.firewall.extraVpnTcpPorts`
- `homelab.firewall.extraUpstreamTcpPorts`

## Local preflight

From this repo checkout:

```bash
nix build .#checks.x86_64-linux.extension-schema-fixtures --no-link
nix build .#checks.x86_64-linux.extension-authoritative-agent-registry-canary --no-link
nix build .#checks.x86_64-linux.extensions-prototype-authoritative-agent-registry-canary --no-link
nix build .#nixosConfigurations.dawnstar.config.system.build.toplevel --no-link
```

Useful eval sanity checks:

```bash
nix eval --json .#nixosConfigurations.dawnstar.config.homelab.extensionsPrototype.instanceId
nix eval --json .#nixosConfigurations.dawnstar.config.homelab.services.integrations.proxy.enable
nix eval --json .#nixosConfigurations.dawnstar.config.homelab.services.apps."agent-registry-canary.mundus.in"
```

Expected:
- instance id = `"agent-registry-canary"`
- proxy integration = `true`
- canary app upstream = `http://127.0.0.1:18091`

## Deploy on dawnstar

Run from `dawnstar` using the checked-out repo path configured on the host:

```bash
homelab-deployd request --action deploy --params '{"flake":"/home/tanmay/nix-homelab-one","host":"dawnstar"}'
```

Then inspect status:

```bash
homelab-deployd request --action status
```

## Verify candidate before confirm

On `dawnstar`, verify:

```bash
systemctl status extension-agent-registry-canary-app.service --no-pager
journalctl -u extension-agent-registry-canary-app.service -n 50 --no-pager
curl -fsS http://127.0.0.1:18091/healthz
```

Also confirm:
- existing `agent-registry.service` on `8097` is still running
- raw port `18091` was not opened directly
- reverse-proxy/service publication for `agent-registry-canary.mundus.in` looks correct

## Confirm or rollback

Confirm healthy candidate:

```bash
homelab-deployd request --action confirm --params '{"deploymentId":"<id-from-status>"}'
```

Force rollback if needed:

```bash
homelab-deployd request --action rollback --params '{"deploymentId":"<id-from-status>"}'
```

## Next canaries

1. `nfc-music-proxy-canary`
   - reuse current `music-assistant-token`
   - in the same host-prep/enablement slice, add a canary-specific alias request so `nfc-music-proxy-canary-token` is materialized from the already-present trusted `nfc-music-proxy` SOPS secret (`proxy_token`) to `/run/secrets/nfc-music-proxy-canary-token`
   - do not request or paste plaintext token values when bootstrapping the canary path
2. `wellness-canary`
   - keep PostgreSQL/core DB provisioning core-owned in the first pass
   - migrate app/publish/health/backup/secret metadata first
