{config, lib, ...}: let
  cfg = config.homelab.core.domains;
  legacyCloudflare = config.homelab.serviceRegistry.cloudflare or {};
  legacyZone = legacyCloudflare.zone or null;
  legacyAddress = legacyCloudflare.address or null;
  legacyEnvironmentFile = legacyCloudflare.environmentFile or null;
  legacyPublicProxied = legacyCloudflare.publicProxied or true;
  legacyVpsRecord = legacyCloudflare.vpsRecord or {};
in {
  options.homelab.core.domains = {
    default = lib.mkOption {
      type = lib.types.str;
      default = if legacyZone != null then legacyZone else "mundus.in";
      description = "Default homelab DNS zone/base domain for backwards-compatible publication.";
    };

    zones = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({name, ...}: {
        options = {
          provider = lib.mkOption {
            type = lib.types.enum ["cloudflare"];
            default = "cloudflare";
            description = "DNS provider for this zone.";
          };

          account = lib.mkOption {
            type = lib.types.str;
            default = "primary";
            description = "Metadata-only Cloudflare account label for review and inventory.";
          };

          publicDnsAddress = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Public address published for public records in this zone.";
          };

          publicProxied = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Whether public service records in this zone should be Cloudflare proxied.";
          };

          credentialsFile = lib.mkOption {
            type = lib.types.nullOr lib.types.path;
            default = null;
            description = "Runtime env/credential file used for DNS updates for this zone.";
          };

          acmeCredentialsFile = lib.mkOption {
            type = lib.types.nullOr lib.types.path;
            default = null;
            description = "Runtime env/credential file used for ACME DNS-01 for this zone.";
          };

          vpsRecord = {
            enable = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "Whether this zone should manage a direct VPS A record.";
            };

            name = lib.mkOption {
              type = lib.types.str;
              default = "vps.${name}";
              description = "FQDN for the direct VPS A record in this zone.";
            };

            proxied = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "Whether the direct VPS A record should be Cloudflare proxied.";
            };
          };
        };
      }));
      default = {};
      description = "Core-owned DNS zone inventory, keyed by base domain.";
    };
  };

  config = lib.mkMerge [
    {
      homelab.core.domains.zones.${cfg.default} = {
        provider = "cloudflare";
        account = lib.mkDefault "primary";
        publicProxied = lib.mkDefault true;
        vpsRecord = {
          enable = lib.mkDefault true;
          name = lib.mkDefault "vps.${cfg.default}";
          proxied = lib.mkDefault false;
        };
      };
    }

    (lib.mkIf (legacyZone != null) {
      homelab.core.domains.zones.${legacyZone} = {
        provider = "cloudflare";
        account = lib.mkDefault "primary";
        publicDnsAddress = lib.mkDefault legacyAddress;
        publicProxied = lib.mkDefault legacyPublicProxied;
        credentialsFile = lib.mkDefault legacyEnvironmentFile;
        acmeCredentialsFile = lib.mkDefault legacyEnvironmentFile;
        vpsRecord = {
          enable = lib.mkDefault (legacyVpsRecord.enable or true);
          name = lib.mkDefault (legacyVpsRecord.name or "vps.${legacyZone}");
          proxied = lib.mkDefault (legacyVpsRecord.proxied or false);
        };
      };
    })

    {
      assertions = [
        {
          assertion = (builtins.hasAttr cfg.default cfg.zones) || cfg.zones == {};
          message = "homelab.core.domains.default must be present in homelab.core.domains.zones when any zones are configured.";
        }
      ];
    }
  ];
}
