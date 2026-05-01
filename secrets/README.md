# Secrets (sops-nix)

This repo is set up to use `sops-nix` so secrets are stored **encrypted** in git.

## Files

- `secrets/trusted/*.yaml`: secrets for trusted hosts/roles
- `secrets/untrusted/*.yaml`: secrets for untrusted hosts/roles

The `.sops.yaml` at the repo root defines which keys can encrypt/decrypt files in
each directory.

## Cloudflare DNS token (for ACME DNS-01)

Create an encrypted secret file (example: `secrets/trusted/cloudflare.yaml`) with
the key `cloudflare_dns_api_token`.

Then reference it via `homelab.secrets.cloudflare` (see `modules/homelab/secrets/default.nix`).

