# Dawnstar canary deploy checklist

Use this for the first real extension-backed canaries on `dawnstar`.

## Rules

- Deploy through `homelab-deployd` only.
- Do **not** use plain `nixos-rebuild switch` for canary rollout.
- Do **not** ask `dawnstar/nix-expert` to deploy, restart, switch, or inspect this repo checkout.
- For secreted canaries later, use `dawnstar/nix-expert` only for metadata-only, write-only secret fulfillment.

## Canary status

First real extension canary already proven:
- `agent-registry-canary`
- stable published registry endpoint remains `agents.mundus.in` on the core-managed service

Current prepared canary target:
- `nfc-music-proxy-canary`

Why next:
- closer to a real service migration than the registry canary
- exercises secret-aware canary behavior while keeping the handwritten production service intact

Current host-local enablement file:
- `hosts/dawnstar/migrations/extensions-canary.nix`

## Important safety notes

`nfc-music-proxy-canary`:
- do **not** open raw port `18090` in AI firewall or extra firewall rules
- keep access via reverse-proxy/service metadata only
- keep the handwritten `nfc-music-proxy.service` and `nfc-player.mundus.in` production path intact during canary phase

The migration module has assertions to fail evaluation if `18090` is opened via:
- `homelab.aiFirewall.lanTcpPorts`
- `homelab.aiFirewall.vpnTcpPorts`
- `homelab.firewall.extraLanTcpPorts`
- `homelab.firewall.extraVpnTcpPorts`
- `homelab.firewall.extraUpstreamTcpPorts`

## Local preflight

From this repo checkout:

```bash
nix build .#checks.x86_64-linux.extension-schema-fixtures --no-link
nix build .#checks.x86_64-linux.extension-authoritative-nfc-music-proxy-canary --no-link
nix build .#checks.x86_64-linux.extensions-prototype-authoritative-nfc-music-proxy-canary --no-link
nix build .#checks.x86_64-linux.extensions-prototype-nfc-canary-secret-bootstrap --no-link
nix build .#checks.x86_64-linux.dawnstar-nfc-canary-host-prep --no-link
nix build .#checks.x86_64-linux.dawnstar-nfc-canary-activation-vm --no-link
nix build .#nixosConfigurations.dawnstar.config.system.build.toplevel --no-link
```

Useful eval sanity checks:

```bash
nix eval --json .#nixosConfigurations.dawnstar.config.homelab.extensionsPrototype.instanceId
nix eval --json .#nixosConfigurations.dawnstar.config.homelab.services.integrations.proxy.enable
nix eval --json .#nixosConfigurations.dawnstar.config.homelab.services.apps."nfc-player-canary.mundus.in"
nix eval --json .#nixosConfigurations.dawnstar.config.homelab.aiSecrets.requests."nfc-music-proxy-canary-token"
```

Expected:
- instance id = `"nfc-music-proxy-canary"`
- proxy integration = `true`
- canary app upstream = `http://127.0.0.1:18090`
- canary secret alias request uses app/key/path = `nfc-music-proxy` / `proxy_token` / `/run/secrets/nfc-music-proxy-canary-token`

Optional VM proof before any real deploy:

```bash
nix build .#checks.x86_64-linux.dawnstar-nfc-canary-activation-vm --no-link
```

This check proves a VM config equivalent to the prepared `hosts/dawnstar/migrations/extensions-canary.nix` host switch can:
- start `extension-nfc-music-proxy-canary-app.service` with mocked runtime secret files
- return HTTP 200 from `http://127.0.0.1:18090/health`
- keep a legacy `nfc-music-proxy.service` running alongside the canary on `8090`
- keep token values in credential files rather than inline in the generated canary service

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
systemctl status extension-nfc-music-proxy-canary-app.service --no-pager
journalctl -u extension-nfc-music-proxy-canary-app.service -n 50 --no-pager
curl -fsS http://127.0.0.1:18090/health
systemctl status nfc-music-proxy.service --no-pager
curl -fsS http://127.0.0.1:8090/health
```

Also confirm:
- current handwritten `nfc-music-proxy.service` remains healthy
- raw port `18090` was not opened directly
- reverse-proxy/service publication for `nfc-player-canary.mundus.in` looks correct
- `music-assistant-token` and `nfc-music-proxy-canary-token` are present at their runtime paths if the candidate is expected to start immediately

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
