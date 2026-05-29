# Headscale canary runbook

## Scope

This runbook covers the simple-first Headscale canary where `vps` hosts the Headscale coordination server on a temporary public TLS port (`8443`) while WireGuard remains the active rollback path. It is an operator runbook only; do not paste preauth keys or other secret values into chat, git, logs, or tickets.

## Safety rules

- Deploy `vps` first; do not enable the Dawnstar Tailscale client until the VPS endpoint is deployed and verified.
- Keep WireGuard enabled and unchanged during the canary.
- Expose only the dedicated TLS endpoint (`https://headscale.mundus.in:8443`); keep the raw Headscale HTTP port closed.
- Do not edit `secrets/**` or add plaintext secrets.
- Do not enable Tailscale on Dawnstar in this slice.

## Sequence

### 1. Prepare and deploy the VPS endpoint

1. Review the `vps` Headscale canary configuration and confirm it publishes `headscale.mundus.in` on TCP `8443` with TLS termination on `vps`.
2. Confirm Cloudflare/DNS for `headscale.mundus.in` is compatible with the canary plan. For the simple canary, keep it DNS-only unless proxy behavior for port `8443` has been explicitly reviewed.
3. Build and deploy `vps` using the approved host process for this repo. This runbook does not authorize a deploy by itself.

### 2. Verify the VPS endpoint and service

On `vps`, verify without printing secrets:

```bash
systemctl status headscale.service
systemctl status nginx.service
ss -ltnp | grep -E ':(8443|8080)'
```

From a client network allowed by the canary policy, verify the public TLS endpoint responds:

```bash
curl -vk https://headscale.mundus.in:8443/health
```

Expected result: the TLS endpoint is reachable on `8443`, Headscale is healthy, and the raw loopback service port is not publicly exposed.

### 3. Create Headscale user and preauth key on VPS

After endpoint verification, create a user and preauth key locally on `vps`. Do not paste the generated key value into chat or git.

```bash
sudo headscale users create tanmay
sudo headscale preauthkeys create --user tanmay --reusable --expiration 24h
```

Record only non-secret metadata as needed, such as the user name, expiration, and whether a reusable key was created.

### 4. Fulfill Dawnstar preauth secret later

Only after the VPS Headscale server is verified, fulfill the Dawnstar client preauth key through the trusted secret fulfillment path. Use the logical/runtime secret name from reviewed metadata, for example `/run/secrets/headscale-dawnstar-preauth-key`, but never paste the key value into chat or commit it.

Do not edit `secrets/**` during this runbook unless the operator explicitly authorizes the trusted secret update flow.

### 5. Prepare Dawnstar client patch and deploy later

Only after the Dawnstar preauth secret is available at runtime:

1. Prepare a separate reviewed patch enabling the Dawnstar Tailscale client.
2. Keep WireGuard enabled.
3. Do not advertise LAN routes until route policy is separately reviewed.
4. Deploy Dawnstar through the managed deploy flow (`homelab-deployd deploy -> verify -> confirm/rollback`), not plain `nixos-rebuild switch`.

## Rollback

If the VPS canary fails or must be closed:

1. Revert the `vps` Headscale canary configuration or disable the Headscale publication.
2. Close public TCP `8443` on `vps`.
3. Verify Headscale is no longer exposed publicly.
4. Leave WireGuard running; existing WireGuard access and public forwarding remain the rollback path.

No Dawnstar Tailscale rollback is needed unless a later Dawnstar client slice has been deployed.
