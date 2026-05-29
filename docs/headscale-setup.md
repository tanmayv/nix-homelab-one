# Headscale setup notes

## Current topology

- `vps` runs the Headscale coordination server.
- Public control endpoint:
  - `https://headscale.mundus.in:8443`
  - temporary dedicated TLS port for the simple-first canary
  - raw Headscale HTTP listens on loopback only
- `dawnstar` runs `tailscaled` as a Headscale client.
- WireGuard remains enabled as rollback.
- Dawnstar does not advertise LAN routes yet.

## Current node addresses

- `dawnstar`: `100.64.0.1`
- Android/user devices receive additional `100.64.0.0/10` addresses from Headscale.

Check from Dawnstar:

```bash
tailscale status
```

Check from VPS:

```bash
sudo headscale nodes list
```

## Joining a user device

Use the normal Tailscale client/app with the custom control server:

```text
https://headscale.mundus.in:8443
```

Create a preauth key on `vps` when adding a device:

```bash
ssh vps
sudo headscale preauthkeys create --user 1 --reusable --expiration 24h
```

Do not paste preauth key values into chat, git, logs, or tickets. Store temporary keys in a password manager if needed.

For easier personal-device onboarding, a longer-lived reusable key may be used temporarily, for example:

```bash
sudo headscale preauthkeys create --user 1 --reusable --expiration 720h
```

Security hardening later should replace this with OIDC login, likely through Authelia.

## SSH to Dawnstar over Headscale

Dawnstar currently exposes SSH for VPN clients on port `2222`, not port `22`.

From a joined client:

```bash
ssh -p 2222 tanmay@100.64.0.1
```

## Dawnstar unattended join

Dawnstar uses a SOPS-managed preauth key at runtime:

```text
/run/secrets/headscale-dawnstar-preauth-key
```

Metadata source:

```text
homelab/ai-secrets.nix
```

Encrypted value source:

```text
secrets/trusted/ai/headscale.yaml
```

If Dawnstar is reinstalled with no preserved Tailscale state, it can rejoin automatically only if the stored preauth key is still valid/reusable. If the key has expired, generate a fresh key on `vps` and update the SOPS secret through the trusted secret flow.

## Reinstall and disaster recovery

### VPS reinstall

To avoid re-registering every device, restore Headscale state:

```text
/var/lib/headscale
```

This contains the Headscale database with users, nodes, and preauth key metadata. If this state is lost, existing phones/laptops/Dawnstar registrations are lost and devices must be re-enrolled.

### Dawnstar reinstall

Dawnstar can recover by either:

1. restoring its Tailscale client state, or
2. using the SOPS-managed preauth key to rejoin Headscale.

The second path requires the preauth key to still be valid. For rebuild resilience, keep a reviewed long-lived reusable Dawnstar key in SOPS or rotate it during recovery.

## Backup requirements

Add/keep these in backup coverage:

- `vps`: `/var/lib/headscale`
- repo: `secrets/trusted/ai/headscale.yaml`
- optionally Dawnstar Tailscale state if we want exact node identity preservation

## Rollback

WireGuard remains the primary rollback path during migration.

If Headscale causes issues:

1. Disable/close public TCP `8443` on `vps`.
2. Disable Dawnstar `homelab.headscale.client.enable` in a reviewed patch.
3. Deploy through the managed flow.
4. Continue using existing WireGuard access.
