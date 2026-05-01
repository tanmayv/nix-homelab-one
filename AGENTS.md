# Repository Guidelines

## Purpose
This repo is a Nix flake for configuring the N150 machine (host output: `dawnstar`) as a homelab server/router. Prefer small, composable NixOS modules over monolithic `configuration.nix` files.

## Project Structure
- `flake.nix`: flake inputs/outputs (NixOS configs, dev tooling).
- `hosts/`: per-machine entrypoints (e.g. `hosts/dawnstar/`).
- `modules/homelab/`: reusable modules grouped by domain (e.g. `modules/homelab/router/`, `modules/homelab/firewall/`, `modules/homelab/home-assistant/`, `modules/homelab/databases/`).
- `scripts/`: small local helpers (e.g. `scripts/print-nics.sh` to identify NIC names/MACs).

## Build, Test, and Development Commands
- `nix flake check`: evaluate flake outputs and run any configured checks.
- `nixos-rebuild test --flake .#dawnstar`: build + boot into the new config (no persistent switch).
- `nixos-rebuild switch --flake .#dawnstar`: apply the config on the target machine.
- `nix fmt`: format Nix files (flake formatter is `alejandra`).

## Coding Style & Naming
- Indentation: 2 spaces in `.nix` files.
- Module naming: `modules/homelab/<feature>/default.nix` exporting a module; options under `homelab.<feature>.*`.
- Host naming: directory name matches flake output (e.g. `hosts/dawnstar/` → `.#dawnstar`).
- Avoid global `pkgs` imports inside modules; use module args (`{ config, lib, pkgs, ... }`).

## Testing Guidelines
- Favor `nix flake check` and `nixos-rebuild test` for validation.
- Keep changes evaluatable on their own; avoid network fetches during evaluation.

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

## Common Workflows

### Add a new service (DNS + exposure category)
1) Register the service in `homelab.serviceRegistry.services` (typically in `hosts/dawnstar/default.nix`):
   - `internalHost` + `port` are informational (used for humans/other modules).
   - `exposure` controls where DNS is published:
     - `lan`: publish only to LAN dnsmasq
     - `vpn`: publish only to LAN dnsmasq (intended for “VPN required”)
     - `public`: publish to LAN dnsmasq + Cloudflare public DNS
2) Add a reverse-proxy vhost on `dawnstar` in `homelab.lanHttpsProxy.vhosts."<fqdn>"` pointing to the upstream.
3) Enforce access:
   - LAN/VPN only services: do not publish to Cloudflare; enforce via firewall/VPN.
   - Public services: publish to Cloudflare and route 80/443 via the VPS edge gateway.

Notes:
- LAN DNS always points to the homelab reverse proxy IP (`homelab.serviceRegistry.lanDns.address`), not the internal service IP.
- Cloudflare DNS always points to the VPS public IP (`homelab.serviceRegistry.cloudflare.address`).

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
- Keep `homelab.edgeFirewall.allowSsh = true;` (default) and optionally restrict `sshAllowedCidrs`.
- Ensure public service records are proxied (orange cloud):
  - `homelab.serviceRegistry.cloudflare.publicProxied = true;` (default)
  - Keep `homelab.serviceRegistry.cloudflare.vpsRecord.proxied = false;` so `vps.<zone>` remains DNS-only for SSH.

How it works:
- `homelab.edgeFirewall` creates nftables sets `cloudflare_ipv4`/`cloudflare_ipv6`.
- A timer refreshes those sets from Cloudflare’s published IP lists.

Operational notes:
- If the Cloudflare IP updater fails on first boot/switch, 80/443 will be blocked until it succeeds.
- Check status: `sudo systemctl status cloudflare-ips-update.service` and `sudo systemctl status cloudflare-ips-update.timer`
- Inspect sets: `sudo nft list set inet filter cloudflare_ipv4` / `sudo nft list set inet filter cloudflare_ipv6`

### Deploying configs
On `dawnstar` these helper commands are installed:
- `switch-dawnstar` → switches `.#dawnstar`
- `switch-vps` → `nixos-rebuild switch --flake .#vps --target-host vps --build-host vps --sudo --ask-sudo-password`
