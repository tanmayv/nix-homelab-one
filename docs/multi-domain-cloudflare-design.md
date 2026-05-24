# Multi-domain / multi-Cloudflare-zone design

Status: design draft  
Date: 2026-05-24

## Problem

The current homelab is primarily modeled around one domain, `mundus.in`:

- most service hostnames are literal `*.mundus.in` FQDNs;
- `homelab.serviceRegistry.cloudflare.zone` is a single zone;
- `homelab.lanHttpsProxy.acme.environmentFile` is effectively global for all ACME DNS-01 certificates;
- `services.cloudflare-ddns` on the VPS has one credential file and one domain list;
- the user-managed overlay has one `network.domain.base` and one Cloudflare zone.

This works for one Cloudflare account/zone, but it does not cleanly support adding `brolabs.ai`, especially if it is in a different Cloudflare account with a different API token.

## Goals

1. Support multiple base domains/zones, for example:

   ```text
   mundus.in
   brolabs.ai
   ```

2. Support different Cloudflare accounts per zone.

3. Allow one service to be reachable from:

   - only one domain;
   - both domains;
   - multiple hostnames in the same or different zones.

4. Keep secrets metadata-only in Nix. Cloudflare tokens are referenced by logical secret/runtime paths, never embedded.

5. Keep the public edge model unchanged where possible:

   ```text
   Cloudflare DNS/proxy -> VPS TCP 80/443 -> WireGuard -> Dawnstar nginx
   ```

6. Preserve backwards compatibility for existing `homelab.services.apps."host.example"` entries.

7. Make multi-domain behavior explicit enough for review before public exposure.

## Non-goals for first slice

- Replacing the VPS TCP-forwarding edge with Cloudflare Tunnel.
- Automatically migrating every hardcoded `*.mundus.in` hostname.
- Removing legacy single-zone options immediately.
- Granting broad API tokens. Tokens should be zone-scoped where possible.

## Key observation

Runtime ingress already supports multiple domains at the nginx layer because vhosts are keyed by FQDN.

The missing pieces are:

1. per-zone DNS credentials and sync;
2. per-zone ACME DNS-01 credentials;
3. a service publication model that can express aliases across domains without duplicating service internals;
4. derived per-zone host lists for VPS/Cloudflare publication.

## Proposed model

Introduce a canonical multi-domain registry under core-owned config:

```nix
homelab.core.domains = {
  default = "mundus.in";

  zones = {
    "mundus.in" = {
      provider = "cloudflare";
      account = "primary"; # metadata label only
      publicDnsAddress = "<vps-ip-or-ddns-target>";
      publicProxied = true;
      credentialsFile = "/run/secrets/cloudflare-mundus-dns-token";
      acmeCredentialsFile = "/run/secrets/cloudflare-mundus-dns-token";
      vpsRecord = {
        enable = true;
        name = "vps.mundus.in";
        proxied = false;
      };
    };

    "brolabs.ai" = {
      provider = "cloudflare";
      account = "brolabs"; # may be a different Cloudflare account
      publicDnsAddress = "<same-vps-ip>";
      publicProxied = true;
      credentialsFile = "/run/secrets/rendered/cloudflare-dns-env";
      acmeCredentialsFile = "/run/secrets/rendered/cloudflare-dns-env";
      vpsRecord = {
        enable = false;
      };
    };
  };
};
```

Legacy aliases can initially lower:

```nix
homelab.serviceRegistry.cloudflare.zone
homelab.serviceRegistry.cloudflare.address
homelab.serviceRegistry.cloudflare.environmentFile
```

into `homelab.core.domains.zones.<zone>` for backwards compatibility.

## Service publication model

Keep the existing single-host form working:

```nix
homelab.services.apps."music.mundus.in" = {
  access = "public";
  upstream = "http://127.0.0.1:8095";
};
```

Add a new alias-capable form:

```nix
homelab.services.apps.music = {
  upstream = "http://127.0.0.1:8095";
  access = "public";

  hosts = [
    {
      name = "music.mundus.in";
      zone = "mundus.in";
      publicDns.enable = true;
      acme.enable = true;
    }
    {
      name = "music.brolabs.ai";
      zone = "brolabs.ai";
      publicDns.enable = true;
      acme.enable = true;
    }
  ];
};
```

For convenience, allow host templates:

```nix
homelab.services.apps.music = {
  upstream = "http://127.0.0.1:8095";
  access = "public";
  hostAliases = [
    { subdomain = "music"; zone = "mundus.in"; }
    { subdomain = "music"; zone = "brolabs.ai"; }
  ];
};
```

The lowering expands this into concrete FQDN host entries.

### Access semantics

Access remains per hostname unless overridden:

```nix
hosts = [
  { name = "music.mundus.in"; access = "lan"; }
  { name = "music.brolabs.ai"; access = "public"; }
];
```

If no per-host access is set, inherit the service-level `access`.

This allows a service to be public on one domain but LAN-only on another.

## Derived outputs

The publish layer should derive these read-only inventories:

```nix
homelab.core.publish.hosts = [ ...all concrete host publications... ];
homelab.core.publish.publicHosts = [ ...all public FQDNs... ];
homelab.core.publish.publicHostsByZone = {
  "mundus.in" = [ "auth.mundus.in" "music.mundus.in" ];
  "brolabs.ai" = [ "music.brolabs.ai" ];
};
```

Each concrete host publication should include:

```nix
{
  name = "music.brolabs.ai";
  zone = "brolabs.ai";
  access = "public";
  upstream = "http://127.0.0.1:8095";
  websockets = true;
  publicDns.enable = true;
  acme.enable = true;
  acme.credentialsFile = "/run/secrets/rendered/cloudflare-dns-env";
}
```

## Cloudflare DNS sync

Do not use one singleton `services.cloudflare-ddns` instance for all domains if zones may belong to different accounts.

Instead, add a core-owned per-zone DNS sync implementation, either:

1. template units:

   ```text
   cloudflare-dns-sync@mundus.in.service
   cloudflare-dns-sync@brolabs.ai.service
   ```

2. or generated named services:

   ```text
   cloudflare-dns-sync-mundus-in.service
   cloudflare-dns-sync-brolabs-ai.service
   ```

Each unit gets exactly one zone and one credential file:

```nix
systemd.services."cloudflare-dns-sync-brolabs-ai" = {
  serviceConfig.EnvironmentFile = "/run/secrets/rendered/cloudflare-dns-env";
  # sync only records where zone == "brolabs.ai"
};
```

In same-token mode, the existing Cloudflare env file is reused for both `mundus.in` and `brolabs.ai`, so the existing token must be operator-extended to cover both zones/accounts. Separate per-zone tokens remain safer and least-privilege when practical: a `brolabs.ai` token only needs access to the `brolabs.ai` zone, and a `mundus.in` token only needs access to the `mundus.in` zone.

### DNS records

For each public host in a zone, manage an A record:

```json
{
  "type": "A",
  "name": "music.brolabs.ai",
  "content": "<vps-public-ip>",
  "proxied": true
}
```

For optional direct VPS records:

```json
{
  "type": "A",
  "name": "vps.mundus.in",
  "content": "<vps-public-ip>",
  "proxied": false
}
```

Do not create `vps.brolabs.ai` by default unless explicitly requested.

## ACME / certificates

Current `lanHttpsProxy` has global ACME Cloudflare credentials. Multi-zone support needs per-vhost ACME credentials.

Target lowering:

```nix
security.acme.certs."music.mundus.in" = {
  dnsProvider = "cloudflare";
  environmentFile = "/run/secrets/cloudflare-mundus-dns-token";
};

security.acme.certs."music.brolabs.ai" = {
  dnsProvider = "cloudflare";
  environmentFile = "/run/secrets/rendered/cloudflare-dns-env";
};
```

`lanHttpsProxy.vhosts.<host>` should either carry:

```nix
acme.credentialsFile = zones.${zone}.acmeCredentialsFile;
```

or `lanHttpsProxy` should look up the host's zone from `homelab.core.domains.zones`.

## Reverse proxy / nginx

For a service exposed on both domains, generate two nginx vhosts with the same upstream:

```nix
services.nginx.virtualHosts."music.mundus.in".locations."/".proxyPass = "http://127.0.0.1:8095";
services.nginx.virtualHosts."music.brolabs.ai".locations."/".proxyPass = "http://127.0.0.1:8095";
```

Access rules are attached per concrete host, not only per service.

## Public edge / VPS

The VPS can continue TCP forwarding all 80/443 traffic to Dawnstar. It does not need to understand the domain name because TLS terminates on Dawnstar nginx.

Required VPS changes:

- consume `publicHostsByZone`;
- run per-zone Cloudflare DNS sync with the appropriate credentials;
- keep the Cloudflare-only firewall behavior for TCP 80/443.

No change is required to the TCP forwarding path.

## Secrets

Current prep uses same-token mode: `brolabs.ai` reuses the existing rendered Cloudflare env file from `homelab.secrets.cloudflare.credentialsFile` (for example `/run/secrets/rendered/cloudflare-dns-env`). Trusted operator work is required outside Nix to ensure that existing token has DNS permissions for both `mundus.in` and `brolabs.ai`, possibly across Cloudflare accounts. No new `cloudflare-brolabs-*` AI secret request is added in this mode.

Separate-token mode remains the safer least-privilege target when practical. In that mode, add separate metadata for a brolabs-specific Cloudflare credential env file and point `homelab.core.domains.zones."brolabs.ai".{credentialsFile,acmeCredentialsFile}` at that path.

No plaintext token values in repo, docs, logs, or chat.

Recommended Cloudflare token permissions per zone:

```text
Zone:DNS:Edit
Zone:Zone:Read
```

scoped only to the specific zone.

## Validation rules

Add assertions:

1. Every public host has a known zone.
2. Every zone used by a public host has `credentialsFile` when DNS sync is enabled.
3. Every zone used by an ACME-enabled host has `acmeCredentialsFile`.
4. A host's FQDN must be inside its declared zone.
5. No two service entries may define the same concrete hostname with conflicting upstream/access settings.
6. Public `brolabs.ai` hostnames must be explicit; no wildcard publication by default.
7. If a zone is in a different Cloudflare account, it must use its own token/credential path.

## Migration plan

### Slice 1: model and tests only

- Add `homelab.core.domains.zones` options.
- Add derived `publicHostsByZone` eval output.
- Keep existing single-zone behavior unchanged.
- Add tests proving `mundus.in` still lowers exactly as before.

### Slice 2: per-zone Cloudflare DNS sync

- Replace or augment VPS `services.cloudflare-ddns` with generated per-zone sync units.
- Keep `mundus.in` behavior equivalent.
- Add a fake Cloudflare API test proving separate tokens are used per zone and never exposed.

### Slice 3: per-vhost ACME credentials

- Extend `lanHttpsProxy` to set `security.acme.certs.<host>.environmentFile` per host.
- Add an eval test with `music.mundus.in` and `music.brolabs.ai` using different credential files.

### Slice 4: alias-capable service publication

- Add `hosts` / `hostAliases` to `homelab.services` entries.
- Lower one service to multiple concrete vhosts and DNS records.
- Preserve current attr-key-as-host form.

### Slice 5: first real `brolabs.ai` canary

Example canary:

```nix
homelab.services.apps."hello.brolabs.ai" = {
  access = "public";
  upstream = "http://127.0.0.1:<canary-port>";
  websockets = false;
};
```

or alias the existing hello-world canary onto both domains.

Validate in order:

1. Nix eval checks.
2. Dawnstar toplevel build.
3. VPS toplevel build.
4. Deployd candidate deploy.
5. DNS record exists in `brolabs.ai`.
6. ACME cert issued for `hello.brolabs.ai`.
7. `curl https://hello.brolabs.ai` succeeds through Cloudflare.

## Example final desired config

```nix
homelab.core.domains = {
  default = "mundus.in";
  zones = {
    "mundus.in" = {
      provider = "cloudflare";
      account = "primary";
      publicDnsAddress = "203.0.113.10";
      credentialsFile = "/run/secrets/cloudflare-mundus-dns-token";
      acmeCredentialsFile = "/run/secrets/cloudflare-mundus-dns-token";
      publicProxied = true;
      vpsRecord.enable = true;
      vpsRecord.name = "vps.mundus.in";
      vpsRecord.proxied = false;
    };

    "brolabs.ai" = {
      provider = "cloudflare";
      account = "brolabs";
      publicDnsAddress = "203.0.113.10";
      credentialsFile = "/run/secrets/rendered/cloudflare-dns-env";
      acmeCredentialsFile = "/run/secrets/rendered/cloudflare-dns-env";
      publicProxied = true;
      vpsRecord.enable = false;
    };
  };
};

homelab.services.apps.music = {
  access = "public";
  upstream = "http://127.0.0.1:8095";
  websockets = true;
  hosts = [
    { name = "music.mundus.in"; zone = "mundus.in"; }
    { name = "music.brolabs.ai"; zone = "brolabs.ai"; }
  ];
};
```

## Open questions

1. Should `brolabs.ai` use the same VPS public IP path, or a Cloudflare Tunnel later?
2. Should the default domain remain `mundus.in` for all platform/control-plane services?
3. Should `brolabs.ai` be allowed for control-plane services, or app services only?
4. Do we want wildcard certs per zone, or one certificate per concrete FQDN? Initial recommendation: one certificate per FQDN for simpler rollout.
5. Should LAN DNS publish `*.brolabs.ai` names too, or only public DNS? Initial recommendation: publish LAN DNS only for hostnames explicitly marked `publishLanDns = true`.
