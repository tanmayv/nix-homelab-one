# Core networking refactor design

Status: active planning input for the next namespace/compatibility slice. The current priority is to define the `homelab.core.*` and `homelab.extension.*` mapping before the bulk namespace refactor, then land compatibility aliases before wider internal rewrites.

## Purpose

The current homelab networking stack works, but it is spread across several modules and host files. After the music stack migration, we should review and refactor it into a clearer, safer, UI-manageable core networking layer.

Goals:

- Make the core network configuration easier for humans and agents to read.
- Preserve safe protected-core ownership for routing, firewall, DNS, VPN, reverse proxy, Cloudflare, and deployd.
- Allow selected operator-owned settings to be changed from the web UI without giving AI broad shell/root access.
- Keep secrets metadata-only in git and fulfill values through write-only trusted flows.
- Support VM-first validation before any real router/VPS deploy.

Non-goals for the first refactor:

- Replacing deployd or bypassing deployd.
- Letting the web UI directly mutate arbitrary Nix files.
- Exposing Cloudflare, DNS, or WireGuard tokens to AI/chat.
- Moving the router/firewall/VPN engines into app extensions.

## Current networking surfaces

Observed core modules and host config:

- `flakes/homelab-services/modules/homelab/router/default.nix`
  - bridge/networkd setup
  - upstream and LAN addresses/CIDRs
  - dnsmasq DNS/DHCP
  - local domain
  - static DHCP leases
- `flakes/homelab-services/modules/homelab/firewall/default.nix`
  - nftables input/forward/NAT
  - LAN/upstream/VPN allowlists
  - raw service port lists
  - LAN traffic accounting
- `flakes/homelab-services/modules/homelab/netns/default.nix`
  - `homelab` network namespace
  - veth attached to LAN bridge
  - optional service moves into namespace
- `flakes/homelab-services/modules/homelab/lan-https-proxy/default.nix`
  - nginx reverse proxy
  - ACME DNS-01 via Cloudflare credentials file
  - local DNS publication for vhosts
- `flakes/homelab-services/modules/homelab/service-registry/default.nix`
  - service inventory
  - LAN DNS publishing
  - Cloudflare DNS sync for public services
- `flakes/homelab-services/modules/homelab/wireguard/default.nix`
  - WireGuard interface and peers
- `flakes/homelab-services/modules/homelab/edge-firewall/default.nix`
  - VPS-side public firewall
  - Cloudflare IP allowlist for selected ports
- `flakes/homelab-services/modules/homelab/edge-https-gateway/default.nix`
  - VPS TCP forwarding for HTTP/HTTPS over WireGuard
- `core/user-managed-interface.nix` and `homelab/user-managed.nix`
  - current web-UI-managed domain and SSH key surface
- `core/control-plane.py`
  - current `/api/config/domain` UI/API path

## Pain points

1. Domain is partially configurable but hostnames are often hard-coded as `*.mundus.in`.
2. Cloudflare-related configuration is split across ACME, service registry, edge firewall, and secrets.
3. Firewall intent is expressed as raw port lists in several places, making review harder.
4. Some network-critical service-specific exceptions live near app config instead of a central policy map.
5. `lan`, `vpn`, `lan+vpn`, `public`, and upstream-home-network semantics are not uniformly modeled across modules.
6. Netns requirements are implicit in service overrides and not represented as first-class service capabilities.
7. Web UI writes only a small user-managed file today; expanding it needs a schema, validation, and deployd-mediated rollout.

## Proposed target model

Introduce two explicit namespaces:

- `homelab.core.*` for protected platform-owned options. These are authoritative for router, firewall, DNS, ingress, VPN, netns, deployd, and secret materialization.
- `homelab.extension.*` for extension-accessible request surfaces. Extensions may declare desired exposure/capabilities here, but core policy decides whether and how to lower them.

A small user-managed overlay may feed approved values into `homelab.core.*`, but the UI should not let extensions or agents mutate protected core internals directly.

## Exact namespace mapping for the first refactor

The first bulk refactor should use the following canonical mapping.

| Current path | Target path | Classification | Notes |
| --- | --- | --- | --- |
| `homelab.router` | `homelab.core.network.router` | core/protected | Router/LAN/DHCP/DNS topology source of truth. |
| `homelab.firewall` | `homelab.core.network.firewall` | core/protected | Raw nftables/NAT policy stays core-owned. |
| `homelab.netns` | `homelab.core.network.netns` | core/protected | Namespace placement and veth topology stay protected. |
| `homelab.wireguard` | `homelab.core.network.vpn.wireguard` | core/protected | VPN topology and peer policy stay protected. |
| `homelab.lanHttpsProxy` | `homelab.core.ingress.lanProxy` | core/protected | Reverse proxy + ACME ingress policy. |
| `homelab.serviceRegistry` | `homelab.core.serviceRegistry` | core/protected | Canonical DNS/service publication inventory. |
| `homelab.services` | `homelab.core.publish` | core/protected | High-level publish/access-policy catalog lowered into proxy + registry. |
| `homelab.edgeFirewall` | `homelab.core.edge.firewall` | core/protected | VPS/public edge firewall policy. |
| `homelab.edgeHttpsGateway` | `homelab.core.edge.httpsGateway` | core/protected | VPS HTTP/HTTPS TCP forwarding path. |
| `homelab.secrets` | `homelab.core.secrets.materialization` | core/protected | Trusted SOPS/runtime secret materialization layer. |
| `homelab.aiSecrets.requests` | `homelab.core.secrets.requests` | core/protected request inventory | Metadata-only secret requests remain core-owned even when requested by extensions. |
| `homelab.aiSecrets.pending` | `homelab.core.secrets.pending` | core/protected inventory | Read-only pending-secret view under the new core namespace. |
| `homelab.aiSecrets.inventory` | `homelab.core.secrets.inventory` | core/protected inventory | Read-only redacted secret inventory under the new core namespace. |
| `homelab.controlPlane` | `homelab.core.controlPlane` | core/protected | Dashboard/API stays protected. |
| `homelab.deployd` | `homelab.core.deployd` | core/protected | Candidate deploy/confirm/rollback stays protected. |
| `homelab.backups` | `homelab.core.backups` | core/protected | Backup inventory/policy remains protected. |
| `homelab.aiFirewall` | `homelab.extension.firewallRequests` | extension request surface | This is the main request bridge agents/extensions may write. |
| `homelab.extensionsPrototype` | `homelab.extension.prototype` | extension request/runtime surface | Experimental lowering surface stays explicitly under `extension`. |
| `homelab.userManaged` | `homelab.userManaged` | operator/user overlay | Keep as the constrained dashboard-written overlay feeding core. |

Modules intentionally deferred from the first bulk rename because they are app/runtime modules rather than core networking/request surfaces:

- `homelab.home-assistant`
- `homelab.mqtt`
- `homelab.lan-dashboard`
- `homelab.helloWorld`
- `homelab.databases.*`
- `homelab.nas`
- `homelab.gpgAgent`
- `homelab.neovim`

Where they are clearly protected platform services, a later cleanup may move them under `homelab.core.apps.*`, `homelab.core.data.*`, or `homelab.core.storage.*`, but that is not required for the networking/request-surface refactor.

### Compatibility strategy

The first implementation slice should:

1. introduce the new canonical paths above,
2. keep old paths building via `lib.mkRenamedOptionModule` or `lib.mkAliasOptionModule`, and
3. avoid any intended runtime behavior change.

Only after that lands should internal references be bulk-updated to prefer the new canonical paths.

### Protected core-owned profile

A future module namespace could be:

```nix
homelab.core.network = {
  enable = true;

  domain = {
    base = "mundus.in";
    lanZone = "mundus.in";
  };

  topology = {
    upstream = {
      interface = "enp4s0";
      cidr = "192.168.0.0/24";
      address = "192.168.0.200/24";
      gateway = "192.168.0.1";
    };
    lan = {
      bridge = "br-lan";
      interfaces = [ "..." ];
      cidr = "10.27.0.0/24";
      address = "10.27.0.1/24";
    };
    vpn = {
      cidr = "10.80.0.0/24";
      interface = "wg0";
    };
  };

  dns = {
    enable = true;
    upstreamServers = [ "8.8.8.8" ];
    staticLeases = [ ];
    records = { };
  };

  ingress = {
    lanProxy.enable = true;
    acme.enable = true;
    cloudflare.enable = true;
  };
};
```

This should initially lower to the existing router/firewall/netns/proxy/service-registry modules rather than replacing them in one step.

### User-managed overlay

Implemented in the current Nix-side overlay slice:

```nix
{
  dawnstar = {
    # legacy back-compat still supported
    domain = "example.com";

    network = {
      domain.base = "example.com"; # preferred over legacy `domain` when set
      acme.email = "operator@example.com";
      dns.upstreamServers = [ "1.1.1.1" "8.8.8.8" ];
      cloudflare = {
        zone = "example.com";
        publicDnsAddress = "203.0.113.10";
        publicProxied = true;
      };
      cloudflared = {
        enable = null;
        tunnelName = null;
        tokenSecretRequest = null;
      };
    };
  };
}
```

What is implemented now:
- legacy `homelab.userManaged.<host>.domain` still lowers for back-compat
- `network.domain.base` takes precedence when set
- safe lowering into canonical core paths only when those target options exist:
  - `homelab.core.network.router.domain`
  - `homelab.core.ingress.lanProxy.acme.email`
  - `homelab.core.network.router.dns.upstreamServers`
  - `homelab.core.serviceRegistry.cloudflare.zone`
  - `homelab.core.serviceRegistry.cloudflare.address`
  - `homelab.core.serviceRegistry.cloudflare.publicProxied`
- `ssh.*.authorizedKeys` behavior remains unchanged

What is reserved/planning-only in this slice:
- `network.cloudflared.enable`
- `network.cloudflared.tunnelName`
- `network.cloudflared.tokenSecretRequest`

These fields are typed and preserved in the user-managed overlay, but they do **not** lower to runtime behavior or secret requests yet.

The UI should not write secrets. If a later slice adds Cloudflare/cloudflared token metadata requests, it should do so through the protected core secret-request flow (for example `homelab.core.secrets.requests.cloudflare-dns-api-token`) without exposing plaintext values.

## Web UI change model

All UI-originated network changes should use a managed workflow:

1. UI validates input against a schema.
2. UI writes only the approved user-managed overlay file.
3. Control plane/deployd creates a candidate build.
4. VM or local eval checks run where practical.
5. deployd applies the candidate with rollback armed.
6. Operator confirms after health checks.

The UI should show:

- current deployed values
- candidate diff
- required secret requests
- validation status
- deployd state
- rollback/confirm state

No UI action should run raw `nixos-rebuild switch`.

## UI-manageable settings

Initial safe settings:

- Base domain / LAN DNS zone.
- ACME email.
- Cloudflare zone name.
- Cloudflare public DNS target address.
- Cloudflare proxy-on/off default for public records.
- DNS upstream resolvers.
- DHCP static leases, with strict MAC/IP validation.
- Service exposure policy for extension-published services, subject to approval rules.

Settings needing extra caution:

- LAN CIDR and router LAN address.
- Upstream interface/address/gateway.
- VPN CIDR and WireGuard endpoint details.
- Firewall raw port exceptions.
- Cloudflare tunnel token or API token metadata.

Likely operator-confirmation-required settings:

- Any CIDR/interface/gateway change.
- Any public exposure change.
- Any firewall opening outside known proxy/VPN paths.
- Any Cloudflare token rotation or new secret request.

## Secret handling

Cloudflare and tunnel credentials must stay metadata-only in git.

Potential secret request names:

- `cloudflare-dns-api-token`
- `cloudflared-tunnel-token`
- `cloudflare-account-id` only if it is treated as sensitive in this environment

Rules:

- UI may create/update secret request metadata.
- Dawnstar/VPS trusted agent may fulfill secrets write-only if explicitly instructed.
- AI/chat must not receive plaintext tokens.
- Services consume tokens via SOPS materialization or systemd credentials/environment files.
- Pending secrets must not brick unrelated deploys; secret-dependent units should skip or fail in a contained way with clear health status.

## Cloudflare / cloudflared design questions

Current code supports Cloudflare DNS sync and ACME credentials, but not a first-class cloudflared tunnel abstraction.

Open questions:

1. Do we want Cloudflare Tunnel as an alternative to the current VPS edge gateway?
2. If yes, is the tunnel hosted on Dawnstar, VPS, or both?
3. Should public services be routed through:
   - Cloudflare DNS A records to VPS,
   - Cloudflare proxy to VPS,
   - cloudflared tunnel directly to Dawnstar,
   - or a selectable ingress profile?
4. How should health checks distinguish DNS sync, tunnel liveness, and app liveness?
5. What is the rollback story if a domain/tunnel change cuts off remote access?

A future model could be:

```nix
homelab.core.network.publicIngress = {
  provider = "vps-gateway"; # or "cloudflared"
  cloudflare = {
    zone = "mundus.in";
    dnsTokenSecret = "cloudflare-dns-api-token";
  };
  cloudflared = {
    enable = false;
    tunnelTokenSecret = "cloudflared-tunnel-token";
  };
};
```

## Extension integration

Extensions should not directly edit `homelab.core.network`, firewall, router, proxy, or secret materialization config. Instead, they should emit requests under `homelab.extension.*`, for example:

```nix
homelab.extension.instances."music-assistant-canary" = {
  publish = {
    host = "music-canary.example.com";
    access = "lan";
    upstream = "http://127.0.0.1:18120";
    websockets = true;
  };
  network = {
    namespace = "homelab";
    requiresDns = true;
  };
  capabilities = {
    nasMediaRoots = [ "/mnt/nas/media/Music" ];
    groups = [ "media_users" ];
    homeAssistant = { mode = "read-write-provider"; };
  };
  secrets = {
    requests = [ "music-assistant-token" ];
  };
};
```

Request categories:

- publish request: host, access class, upstream, websockets
- DNS request: LAN DNS, public DNS, or none
- firewall request: ideally none for HTTP apps; proxy should terminate exposure
- netns request: host namespace, homelab namespace, or dedicated namespace
- capability request: NAS media root, media group, Home Assistant API, MQTT, DB
- secret request: logical secret names only, lowered by core into metadata-only secret requests

Core networking remains the policy owner and lowers approved `homelab.extension.*` requests into:

- reverse proxy vhosts
- service registry records
- LAN DNS A records
- Cloudflare DNS records
- firewall allowlists
- netns placement

## Refactor phases

### Phase 0 — Inventory and tests

- Capture current Dawnstar/VPS networking inventory.
- Add eval checks for current domain, DNS records, proxy vhosts, firewall ports, and Cloudflare records.
- Add a deployd VM test for a domain-only candidate change.

### Phase 1 — Canonical network profile facade

- Add `homelab.core.network` facade options.
- Lower them to existing `homelab.router`, `homelab.firewall`, `homelab.lanHttpsProxy`, `homelab.serviceRegistry`, and edge modules.
- Keep old options working with aliases/compatibility.

### Phase 2 — Replace hard-coded domains

- Convert hard-coded `*.mundus.in` hostnames to helpers derived from the canonical domain.
- Keep explicit override support for special cases.
- Add checks that no production hostnames accidentally remain hard-coded outside approved fixtures/docs.

### Phase 3 — Web UI overlay schema

- Extend `homelab.userManaged` with `network` sub-options that feed validated values into `homelab.core.network`, not directly into legacy router/firewall/proxy modules.
- Add JSON/API validation in the control plane.
- Add candidate diff and deployd request flow.
- Add guardrails for public exposure and CIDR/interface changes.

### Phase 4 — Secret request UX

- Add UI for creating Cloudflare/cloudflared secret requests.
- Show pending/fulfilled metadata only.
- Add write-only fulfillment instructions for trusted host agents.

### Phase 5 — Public ingress profiles

- Model current VPS edge gateway as one public ingress provider.
- Optionally add cloudflared as another provider.
- Ensure rollback/health checks cover DNS, tunnel/gateway, and app paths.

### Phase 6 — Cleanup old surfaces

After compatibility has soaked:

- Remove duplicated hard-coded service hostnames.
- Remove raw app-owned firewall openings where proxy/service-registry policy covers them.
- Deprecate old direct option paths only after migration checks pass.

## Testing strategy

Required before real deploys:

- `nix build .#nixosConfigurations.dawnstar.config.system.build.toplevel --no-link`
- `nix build .#nixosConfigurations.vps.config.system.build.toplevel --no-link`
- eval checks for generated DNS/proxy/firewall outputs
- deployd VM test for rollback on bad network candidate
- test-vm activation for any Dawnstar-facing network change when practical

Runtime checks after deployd candidate:

- deployd health profiles: base/router/ingress/vpn/services
- `dnsmasq` resolves LAN services
- reverse proxy answers representative LAN and public/vpn services
- Cloudflare DNS sync succeeds when enabled
- WireGuard remains reachable
- no unexpected raw ports opened

## Open questions

- Should `lan+vpn` become a first-class service registry exposure, or remain proxy-specific?
- Should upstream-home-network access be distinct from LAN access?
- Should the UI allow DHCP static leases in v1?
- Should domain changes automatically rewrite all extension instance hostnames, or should instances pin hostnames?
- What is the safest recovery path if a UI-applied domain/DNS change breaks access?
- Should cloudflared replace the VPS edge gateway or coexist as a selectable profile?

## Immediate next steps

1. Add the first compatibility slice introducing the canonical paths above while keeping legacy paths working.
2. Add eval checks proving selected old/new paths resolve to equivalent values for key surfaces (`aiFirewall`, `aiSecrets`, `deployd`, proxy/registry wiring).
3. Bulk-update internal references to prefer `homelab.core.*` and `homelab.extension.*` only after compatibility aliases land.
4. Update control-plane and operator docs to state that extensions/agents may request only `homelab.extension.*`, while `homelab.core.*` stays protected.
5. After the namespace compatibility layer is in place, resume Music Assistant / MiniDLNA migration work against the new naming.
