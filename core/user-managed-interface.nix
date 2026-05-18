{
  config,
  lib,
  options,
  ...
}: let
  allCfg = config.homelab.userManaged;
  hostCfg = lib.attrByPath [config.networking.hostName] {} allCfg;
  sshCfg = hostCfg.ssh or {};
  networkCfg = hostCfg.network or {};

  optionExists = path: lib.hasAttrByPath path options;

  legacyDomain = hostCfg.domain or null;
  networkDomain = lib.attrByPath ["domain" "base"] null networkCfg;
  effectiveDomain = if networkDomain != null then networkDomain else legacyDomain;
  acmeEmail = lib.attrByPath ["acme" "email"] null networkCfg;
  dnsUpstreamServers = lib.attrByPath ["dns" "upstreamServers"] null networkCfg;
  cloudflareZone = lib.attrByPath ["cloudflare" "zone"] null networkCfg;
  cloudflarePublicDnsAddress = lib.attrByPath ["cloudflare" "publicDnsAddress"] null networkCfg;
  cloudflarePublicProxied = lib.attrByPath ["cloudflare" "publicProxied"] null networkCfg;
in {
  options.homelab.userManaged = lib.mkOption {
    default = {};
    description = "Host-specific declarative user-managed config edited by the dashboard.";
    type = lib.types.attrsOf (lib.types.submodule ({...}: {
      options = {
        domain = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Optional host-specific domain override.";
        };

        network = lib.mkOption {
          default = {};
          description = "Optional host-specific network overlay managed declaratively by the dashboard.";
          type = lib.types.submodule ({...}: {
            options = {
              domain.base = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = "Optional base domain override. Preferred over the legacy top-level `domain` field when set.";
              };

              acme.email = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = "Optional ACME account email override for the LAN proxy.";
              };

              dns.upstreamServers = lib.mkOption {
                type = lib.types.nullOr (lib.types.listOf lib.types.str);
                default = null;
                description = "Optional upstream DNS resolver list override.";
              };

              cloudflare = {
                zone = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = "Optional Cloudflare zone override.";
                };

                publicDnsAddress = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = "Optional public IPv4 address to publish for Cloudflare-managed records.";
                };

                publicProxied = lib.mkOption {
                  type = lib.types.nullOr lib.types.bool;
                  default = null;
                  description = "Optional default Cloudflare orange-cloud setting for public service records.";
                };
              };

              cloudflared = {
                enable = lib.mkOption {
                  type = lib.types.nullOr lib.types.bool;
                  default = null;
                  description = "Reserved planning field for a future cloudflared overlay; not lowered to runtime behavior in this slice.";
                };

                tunnelName = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = "Reserved planning field for a future cloudflared tunnel name; not lowered in this slice.";
                };

                tokenSecretRequest = lib.mkOption {
                  type = lib.types.nullOr lib.types.bool;
                  default = null;
                  description = "Reserved planning field for a future cloudflared token metadata request; not lowered in this slice.";
                };
              };
            };
          });
        };

        ssh = lib.mkOption {
          default = {};
          type = lib.types.attrsOf (lib.types.submodule ({...}: {
            options.authorizedKeys = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [];
              description = "Additional SSH authorized keys managed declaratively by the dashboard.";
            };
          }));
        };
      };
    }));
  };

  config = lib.mkMerge [
    (lib.mkIf (effectiveDomain != null && optionExists ["homelab" "core" "network" "router" "domain"]) {
      homelab.core.network.router.domain = effectiveDomain;
    })

    (lib.mkIf (acmeEmail != null && optionExists ["homelab" "core" "ingress" "lanProxy" "acme" "email"]) {
      homelab.core.ingress.lanProxy.acme.email = acmeEmail;
    })

    (lib.mkIf (dnsUpstreamServers != null && optionExists ["homelab" "core" "network" "router" "dns" "upstreamServers"]) {
      homelab.core.network.router.dns.upstreamServers = dnsUpstreamServers;
    })

    (lib.mkIf (cloudflareZone != null && optionExists ["homelab" "core" "serviceRegistry" "cloudflare" "zone"]) {
      homelab.core.serviceRegistry.cloudflare.zone = cloudflareZone;
    })

    (lib.mkIf (cloudflarePublicDnsAddress != null && optionExists ["homelab" "core" "serviceRegistry" "cloudflare" "address"]) {
      homelab.core.serviceRegistry.cloudflare.address = cloudflarePublicDnsAddress;
    })

    (lib.mkIf (cloudflarePublicProxied != null && optionExists ["homelab" "core" "serviceRegistry" "cloudflare" "publicProxied"]) {
      homelab.core.serviceRegistry.cloudflare.publicProxied = cloudflarePublicProxied;
    })

    {
      users.users.root.openssh.authorizedKeys.keys = lib.mkAfter (lib.attrByPath ["root" "authorizedKeys"] [] sshCfg);
      users.users.tanmay.openssh.authorizedKeys.keys = lib.mkAfter (lib.attrByPath ["tanmay" "authorizedKeys"] [] sshCfg);
    }
  ];
}
