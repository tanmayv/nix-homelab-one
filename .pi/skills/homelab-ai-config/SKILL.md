---
name: homelab-ai-config
description: Safely edit the homelab AI-managed configuration in this repo. Use for adding or changing AI-managed services, packages, published endpoints, firewall port requests, and AI secret metadata while staying within the allowed write boundary.
allowed-tools: read edit write bash
---

# Homelab AI Config

This skill is for working on the AI-managed layer only.

## Allowed writes

Only edit:
- `homelab/ai-managed-module.nix`
- `homelab/ai-secrets.nix`

Do not edit:
- `core/**`
- `hosts/**`
- `flake.nix`
- `flakes/homelab-orchestration/**`
- `secrets/**`


If a task requires changing those files, stop and say the change is outside the AI-managed boundary.
However if user explicitly asks you to edit the above files, its okay to do that.

## What this layer is allowed to manage

Inside `homelab/ai-managed-module.nix`, prefer only:
- `services.*`
- `systemd.services.*`
- `environment.systemPackages`
- `homelab.services.*`
- `homelab.aiFirewall.*`
- `homelab.backups.items.*`
- self-registering module publish options like `homelab.<feature>.publish.*`

Do not set:
- `networking.*`
- `homelab.firewall.*`
- `homelab.router.*`
- `homelab.wireguard.*`
- `homelab.deployd.*`

## When adding a new service

Before adding a new published service, ask the user for:
- the hostname/subdomain under their domain
- the accessibility level: `lan`, `lan+vpn`, or `public`

If they do not specify accessibility, default to `lan` and say that is the safer default.

Example questions:
- "What URL/hostname should this use under your domain?"
- "Should it be LAN-only, LAN+VPN, or public?"

## Common patterns

### Publish an existing app/service

Prefer `homelab.services.services` or `homelab.services.apps`:

```nix
homelab.services.services."nas.mundus.in" = {
  access = "lan+vpn";
  upstream = "http://10.27.0.10:8181";
  websockets = true;
};
```

Use access values exactly:
- `lan`
- `lan+vpn`
- `public`

### Publish a self-registering module

Prefer module publish options when they exist:

```nix
homelab.home-assistant.publish = {
  enable = true;
  host = "home-assistant.mundus.in";
  access = "lan+vpn";
};
```

### Request firewall openings

Only request via `homelab.aiFirewall.*`:

```nix
homelab.aiFirewall.lanTcpPorts = [ 1234 ];
```

### Add backup coverage for a service

Whenever you add a new service with persistent state, also add a `homelab.backups.items.<name>` entry describing:
- state directories to back up
- required secrets or secret paths
- short recovery notes

Example:

```nix
homelab.backups.items.my-app = {
  paths = [ "/var/lib/my-app" ];
  requiredSecrets = [ "/run/secrets/my-app-api-key" ];
  recoveryNotes = [
    "Restore /var/lib/my-app before starting my-app.service."
  ];
};
```

If the service is stateless, say so explicitly in your summary.

### Request a secret

Add metadata only to `homelab/ai-secrets.nix`:

```nix
requests.my-app-api-key = {
  app = "my-app";
  key = "api_key";
  owner = "my-app";
  group = "my-app";
  mode = "0400";
  path = "/run/secrets/my-app-api-key";
  restartUnits = [ "my-app.service" ];
};
```

Never add plaintext secret values.

## Workflow

1. Read:
   - `homelab/ai-managed-module.nix`
   - `homelab/ai-secrets.nix`
   - `AGENTS.md`
2. Make the smallest change possible.
3. Validate:

```bash
./scripts/check-ai-boundaries.sh
nix flake check
```

4. If you created a new tracked file (especially under `secrets/**`), run `git add <path>` before validation/deploy. New files that are not added may be invisible to flake evaluation from the git repo.

5. If you need to trigger a deploy/switch without sudo, prefer the control plane HTTP API:

```bash
curl -X POST http://127.0.0.1:9080/api/deployd/deploy \
  -H 'content-type: application/json' \
  -d '{}'
```

You may also pass explicit deploy parameters:

```bash
curl -X POST http://127.0.0.1:9080/api/deployd/deploy \
  -H 'content-type: application/json' \
  -d '{"flake":"/home/tanmay/nix-homelab-config","host":"dawnstar"}'
```

Prefer this over direct `homelab-deployd request ...` when the Unix socket is root-only.

6. Summarize:
- changed files
- published hosts / ports / services affected
- backup state/secret coverage added or confirmed stateless
- whether a new secret request was added
- whether deployd health expectations might be affected

## Notes

- Keep `homelab.services` the source of truth for proxy/DNS publication.
- Prefer declarative NixOS options over ad-hoc shell snippets.
- If a service needs a secret, wire a path under `/run/secrets/...`, not plaintext.
- If a change affects ingress/listeners, mention that deployd health may need re-checking.
- For non-sudo deploys, use the control plane HTTP API on `127.0.0.1:9080` instead of assuming direct socket access to `homelab-deployd`.
