# Repository Guidelines

## Purpose
This repo is a Nix flake for configuring the N150 machine (host output: `dawnstar`) as a homelab server/router. Prefer small, composable NixOS modules over monolithic `configuration.nix` files.

## Project Structure
- `flake.nix`: root appliance flake; wires hosts to library flakes.
- `hosts/`: per-machine entrypoints (e.g. `hosts/dawnstar/`, `hosts/vps/`, `hosts/deployd-vm/`).
- `homelab/ai-managed-module.nix`: AI-managed services/packages/service-catalog module shared by `dawnstar` and `vps` where appropriate.
- `homelab/ai-secrets.nix`: AI-managed secret metadata requests (no secret values).
- `core/interface.nix`: guardrail module for deployd protection and AI-exposed firewall inputs.
- `core/secrets-interface.nix`: maps AI secret requests to root-managed SOPS secrets.
- `flakes/homelab-services/`: reusable routing/service NixOS modules.
- `flakes/homelab-orchestration/`: deployd, healthcheck, rollback-helper, and orchestration modules.
- `scripts/`: small local helpers (e.g. `scripts/print-nics.sh`, `scripts/run-deployd-vm.sh`).
- `docs/`: architecture and deployd design/testing docs.
- `docs/hardening-todo.md`: remaining tasks to enforce AI/core write boundaries, secret custody, and CI validation.
- `docs/byo-agent-workflow.md`: remote bring-your-own-agent workflow for editing, validating, deploying, and observing without running AI on `dawnstar`.
- `docs/mcp-capability-design.md`: proposed MCP capability split for remote workspace editing and deploy/status/log access.

## Architecture
- `dawnstar` is the homelab/router node. It runs LAN DNS (`dnsmasq`), reverse proxying, and most private services.
- `vps` is the public edge. It terminates public IP ownership, restricts 80/443 to Cloudflare IPs, and forwards 80/443 over WireGuard to `dawnstar`.
- WireGuard is hub-and-spoke:
  - `vps` = server `10.80.0.1/24`
  - `dawnstar` = peer `10.80.0.2/32`
  - roaming clients = other peers in `10.80.0.0/24`
- Public DNS is managed on `vps` via native `services.cloudflare-ddns`, derived from shared service metadata.
- LAN DNS is served on `dawnstar` via `homelab.router.dns` and generated from shared service metadata.
- TLS terminates on `dawnstar`; `vps` just TCP-forwards 80/443 to `dawnstar` over WireGuard.

## Build, Test, and Development Commands
- `nix flake check`: evaluate flake outputs and run any configured checks.
- `nixos-rebuild test --flake .#dawnstar`: build + boot into the new config (no persistent switch).
- `nix fmt`: format Nix files (flake formatter is `alejandra`).
- `./scripts/run-deployd-vm.sh`: build and boot the disposable deployd VM test target.
- `homelab-deployd request --action status`: inspect deployd over its local Unix socket.
- `homelab-deployd request --action deploy --params '{...}'`: trigger candidate deploys through deployd.
- `homelab-deployd request --action confirm --params '{"deploymentId":"..."}'`: confirm a healthy candidate.
- `homelab-deployd request --action rollback --params '{"deploymentId":"..."}'`: force rollback.

## Coding Style & Naming
- Indentation: 2 spaces in `.nix` files.
- Module naming: `modules/homelab/<feature>/default.nix` exporting a module; options under `homelab.<feature>.*`.
- Host naming: directory name matches flake output (e.g. `hosts/dawnstar/` → `.#dawnstar`).
- Avoid global `pkgs` imports inside modules; use module args (`{ config, lib, pkgs, ... }`).
- Prefer declarative NixOS options/modules over custom shell scripts, activation snippets, and one-off systemd services.
- Prefer native NixOS modules over custom API sync scripts when possible.
- When a module publishes an existing service under `services.*`, register it in `homelab.services.services`.
- When a module publishes custom/bespoke app code, register it in `homelab.services.apps`.
- Prefer self-registering modules (`homelab.<feature>.publish.*`) over host-local duplicated reverse-proxy/DNS definitions.
- Keep `homelab.services` as the single source of truth for exposure/access policy, proxy vhosts, and DNS publication.
- Use `access = "lan" | "lan+vpn" | "public"` instead of ad-hoc nginx allow/deny snippets wherever possible.
- When adding a service with persistent state, also register its backup coverage in `homelab.backups.items` (state paths, required secrets, and short recovery notes).

## Testing Guidelines
- Favor `nix flake check` and `nixos-rebuild test` for validation.
- For deploy/switch/rollback work, validate first in `.#deployd-vm` using `./scripts/run-deployd-vm.sh` before touching `dawnstar`.
- Prefer `homelab-deployd` for build/switch/confirm/rollback lifecycle testing instead of direct `nixos-rebuild switch` on managed hosts.
- Keep changes evaluatable on their own; avoid network fetches during evaluation.
- When adding or changing services, also update the relevant deployd health expectations so candidate deploys can correctly pass/fail.

## Commit & Pull Request Guidelines
- No established git history yet; use Conventional Commits (e.g. `feat(router): add LAN bridge`).
- PRs: include a short summary, the affected host(s) (`dawnstar`), and how you validated (`nix flake check`, `nixos-rebuild test`).

## Security & Configuration Tips
- Keep secrets out of git (use `sops-nix` or `agenix` when needed).
- Be explicit about firewall openings; document any exposed ports in the module that opens them.
- Prefer key-based SSH auth; only enable password/KbdInteractive auth when you explicitly need it.

### Adding or updating SOPS secrets
This repo uses `sops-nix`; SOPS config lives in `.sops.yaml` and encrypted files live under `secrets/trusted/` or `secrets/untrusted/`.

Important:
- Never commit plaintext secrets or echo tokens into logs.
- If `sops` prompts for pinentry/YubiKey during automation, use the deployed host age key on `dawnstar` instead:
  - `sudo env SOPS_AGE_KEY_FILE=/run/secrets.d/age-keys.txt nix shell nixpkgs#sops -c sops ...`
- `/run/secrets.d/age-keys.txt` exists only on the target system after sops-nix activation and lets root edit existing SOPS files without pinentry.

Common commands:
- Decrypt/view a file:
  - `sudo env SOPS_AGE_KEY_FILE=/run/secrets.d/age-keys.txt nix shell nixpkgs#sops -c sops -d secrets/trusted/cloudflare.yaml`
- Set/update one key non-interactively:
  - `sudo env SOPS_AGE_KEY_FILE=/run/secrets.d/age-keys.txt nix shell nixpkgs#sops -c sops set secrets/trusted/cloudflare.yaml '["key_name"]' '"secret-value"'`
- Avoid shell history/log leaks for real secrets by passing through an environment variable:
  - `read -rs SECRET_VALUE`
  - `sudo --preserve-env=SECRET_VALUE env SOPS_AGE_KEY_FILE=/run/secrets.d/age-keys.txt nix shell nixpkgs#sops -c sops set secrets/trusted/cloudflare.yaml '["key_name"]' '"'"$SECRET_VALUE"'"'`
  - `unset SECRET_VALUE`

Wire the secret into NixOS with `sops.secrets.<name>` (often inside `modules/homelab/secrets/default.nix`) and expose only a path such as `/run/secrets/<name>` to services/scripts. Validate with `nix flake check` or `nixos-rebuild build --flake .#dawnstar`, then switch.

## Health-Check and deployd Guidance

### When adding new features or services
- Decide whether the feature should affect deployd health checks.
- If the feature is critical to declaring a host healthy, add it to the appropriate deployd profile (`base`, `router`, `ingress`, `vpn`, `services`) or extend the healthcheck implementation.
- Keep VM health expectations looser than `dawnstar` where appropriate (e.g. `deployd-vm` only expects HTTP on `80`, not HTTPS on `443`).
- Prefer profile-driven health checks over ad-hoc post-switch shell commands.

### deployd lifecycle expectations
- Deploys are candidate-first: a successful switch is not automatically stable.
- A deployment becomes stable only after local health checks pass and the candidate is confirmed.
- Rollback must remain host-local and independent of remote connectivity.
- `nixos-rebuild switch` by itself does not provide deployd rollback semantics; confirm-timeout and health-triggered rollback only apply when the deployment is initiated through `homelab-deployd`.
- If you change ingress, routing, DNS, VPN, or service listeners, re-check the corresponding deployd health profiles.

### Preferred deploy workflow on managed hosts
1) `nix flake check`
2) test behavior in `deployd-vm` when practical
3) use `homelab-deployd request --action deploy ...` on the target host
4) inspect `status` and `healthcheck`
5) confirm the deployment, or let deployd auto-rollback on timeout/failure

## Common Workflows

### Add a new published endpoint
Preferred order:
1) If the module already supports self-registration, set `homelab.<feature>.publish = { enable = true; host = "<fqdn>"; access = "lan" | "lan+vpn" | "public"; };`
2) If it is backed by an existing NixOS service or packaged app, add it to `homelab.services.services`.
3) If it is bespoke/custom code, add it to `homelab.services.apps`.

Example:
```nix
homelab.services.services."nas.mundus.in" = {
  access = "lan+vpn";
  upstream = "http://10.27.0.10:8181";
};

homelab.services.apps."ha-status.mundus.in" = {
  access = "public";
  upstream = "http://127.0.0.1:8091";
  websockets = false;
};
```

What `access` means:
- `lan`: publish to LAN DNS only; nginx ACL allows trusted local networks only.
- `lan+vpn`: publish to LAN DNS only; nginx ACL allows trusted local networks + VPN CIDR.
- `public`: publish to LAN DNS and public Cloudflare DNS.

Notes:
- Do not manually duplicate reverse-proxy vhosts and DNS records when using `homelab.services`.
- LAN DNS points at the reverse proxy address on `dawnstar`, not the backend service IP.
- Public DNS is derived on `vps` from `homelab.services.publicHosts`.

### Add a new WireGuard peer (iPhone / laptop)
This repo uses a hub model:
- `vps` is the WireGuard server (`10.80.0.1/24`)
- `dawnstar` is a peer (`10.80.0.2/32`) and provides access to homelab LAN services
- roaming clients (e.g. iPhone) are peers (e.g. `10.80.0.3/32`)

To add a peer:
1) Add a new peer entry under `hosts/vps/default.nix` → `homelab.wireguard.peers` with:
   - `publicKey = "<device pubkey>"`
   - `allowedIPs = [ "10.80.0.X/32" ]`
2) Ensure the `dawnstar` peer on the VPS routes homelab subnets you want reachable over VPN (example patterns):
   - `10.27.0.0/24` (homelab LAN)
   - specific hosts like `192.168.0.200/32` if split DNS returns them
3) On `dawnstar`, ensure the VPS peer `AllowedIPs` includes `10.80.0.0/24` so `dawnstar` accepts traffic sourced from other VPN peers routed via the VPS.

Quick verification commands:
- On the VPS: `sudo wg show` (new peer should show handshakes when connected)
- On dawnstar: `sudo wg showconf wg0` (confirm `AllowedIPs` for the VPS peer includes `10.80.0.0/24`)

### Cloudflare-only public ingress on the VPS (80/443)
To ensure the VPS only accepts HTTP/HTTPS from Cloudflare (and does not block SSH):
- Set `homelab.edgeFirewall.cloudflareOnlyTcpPorts = [ 80 443 ];` on `vps`.
- Keep `homelab.edgeFirewall.allowSsh = true;` (default).
- Ensure public service records are proxied in `services.cloudflare-ddns.proxied` (this is derived from shared public service metadata; keep `vps.<zone>` DNS-only for SSH).

How it works:
- `homelab.edgeFirewall` creates nftables sets `cloudflare_ipv4`/`cloudflare_ipv6`.
- A timer refreshes those sets from Cloudflare’s published IP lists.
- `services.cloudflare-ddns` on `vps` manages public DNS records for hosts derived from `homelab.services.publicHosts`.

Operational notes:
- If the Cloudflare IP updater fails on first boot/switch, 80/443 will be blocked until it succeeds.
- Check status: `sudo systemctl status cloudflare-ips-update.service` and `sudo systemctl status cloudflare-ips-update.timer`
- Inspect sets: `sudo nft list set inet filter cloudflare_ipv4` / `sudo nft list set inet filter cloudflare_ipv6`

### Deploying configs
On `dawnstar` these helper commands are installed:
- `switch-dawnstar` → direct switch helper for `.#dawnstar` (this is a plain `nixos-rebuild switch`, not a deployd-managed candidate deploy)
- `switch-vps` → `nixos-rebuild switch --flake .#vps --target-host vps --build-host vps --sudo --ask-sudo-password`

Preferred managed-host operations should go through deployd:
- `homelab-deployd request --action status`
- `homelab-deployd request --action deploy --params '{"flake":"/home/tanmay/nix-homelab-config","host":"dawnstar"}'`
- `homelab-deployd request --action confirm --params '{"deploymentId":"..."}'`
- `homelab-deployd request --action rollback --params '{"deploymentId":"..."}'`
