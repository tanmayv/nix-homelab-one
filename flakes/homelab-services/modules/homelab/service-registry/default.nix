{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.homelab.serviceRegistry;

  cloudflareCredentialsFile =
    if (config.homelab.secrets.enable or false) && (config.homelab.secrets.cloudflare.enable or false)
    then config.homelab.secrets.cloudflare.credentialsFile
    else null;

  servicesList = lib.attrValues cfg.services;
  servicesForLanDns = builtins.filter (s: s.dns.lan.enable) servicesList;
  servicesForCloudflare = builtins.filter (s: s.exposure == "public") servicesList;

  lanPublishAddressDefault =
    if (config.homelab.lanHttpsProxy.enable or false)
    then config.homelab.lanHttpsProxy.publishDns.address
    else if (config.homelab.router.enable or false)
    then lib.head (lib.splitString "/" config.homelab.router.lanAddress)
    else "127.0.0.1";

  vpsRecordList =
    if cfg.cloudflare.enable && cfg.cloudflare.vpsRecord.enable
    then [
      {
        name = cfg.cloudflare.vpsRecord.name;
        type = "A";
        content = cfg.cloudflare.address;
        ttl = cfg.cloudflare.ttl;
        proxied = cfg.cloudflare.vpsRecord.proxied;
      }
    ]
    else [];

  cloudflareRecordsJson = builtins.toJSON (
    map
    (s: {
      name = s.host;
      type = "A";
      content = cfg.cloudflare.address;
      ttl = cfg.cloudflare.ttl;
      proxied = cfg.cloudflare.publicProxied;
    })
    servicesForCloudflare
    ++ vpsRecordList
  );
in {
  options.homelab.serviceRegistry = {
    enable = lib.mkEnableOption "Service registry for consistent DNS publishing (LAN + Cloudflare)";

    services = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({name, ...}: {
        options = {
          host = lib.mkOption {
            type = lib.types.str;
            default = name;
            description = "Service hostname (defaults to the attrset key).";
          };

          internalHost = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Internal service host/IP (informational; not used directly for DNS).";
            example = "10.27.0.2";
          };

          port = lib.mkOption {
            type = lib.types.nullOr lib.types.port;
            default = null;
            description = "Internal service port (informational; not used directly for DNS).";
            example = 8123;
          };

          exposure = lib.mkOption {
            type = lib.types.enum [
              "lan"
              "vpn"
              "public"
            ];
            default = "lan";
            description = ''
              Exposure category:

              - `lan`: local network only (publish to LAN DNS; do not publish to Cloudflare).
              - `vpn`: remote access only via VPN (publish to LAN DNS; do not publish to Cloudflare).
              - `public`: accessible to anyone (publish to LAN DNS and Cloudflare).

              Note: this module controls DNS publishing. Network access control is enforced separately
              (firewall / reverse proxy / VPN).
            '';
          };

          dns = {
            lan = {
              enable = lib.mkOption {
                type = lib.types.bool;
                default = true;
                description = "Publish this hostname into the LAN dnsmasq zone (homelab.router.dns).";
              };
            };

            cloudflare = {
              enable = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Publish this hostname to Cloudflare public DNS (A record).";
              };
            };
          };
        };
      }));
      default = {};
      description = "Registry of services keyed by hostname.";
      example = lib.literalExpression ''
        {
          "home-assistant.mundus.in" = {
            internalHost = "10.27.0.2";
            port = 8123;
            exposure = "public";
          };
        }
      '';
    };

    publicHosts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      default = [];
      description = "Derived list of service hostnames with exposure = public.";
    };

    vpnHosts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      default = [];
      description = "Derived list of service hostnames with exposure = vpn.";
    };

    lanHosts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      default = [];
      description = "Derived list of service hostnames with exposure = lan.";
    };

    lanDns = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable publishing selected services to homelab.router.dns.";
      };

      address = lib.mkOption {
        type = lib.types.str;
        default = lanPublishAddressDefault;
        description = ''
          IPv4 address to publish for LAN DNS A records. Typically the address of your reverse proxy
          (e.g. dawnstar upstream IP if you want both LAN + upstream subnets to reach it).
        '';
      };
    };

    cloudflare = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Enable syncing selected services into Cloudflare DNS (public A records).";
      };

      zone = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Cloudflare zone name (e.g. mundus.in). Required when Cloudflare sync is enabled.";
      };

      address = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "IPv4 address to publish for Cloudflare A records (typically the VPS public IP).";
      };

      proxied = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Whether to enable Cloudflare proxy (orange cloud) for created records. Prefer `publicProxied` + `vpsRecord.proxied` for split behavior.";
      };

      publicProxied = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Whether to enable Cloudflare proxy (orange cloud) for public service records (exposure = public).";
      };

      ttl = lib.mkOption {
        type = lib.types.int;
        default = 300;
        description = "TTL in seconds for Cloudflare DNS records (ignored when proxied on some plans).";
      };

      vpsRecord = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Manage an A record for vps.<zone> pointing at cloudflare.address.";
        };

        proxied = lib.mkOption {
          type = lib.types.bool;
          default = cfg.cloudflare.proxied;
          description = "Whether to enable Cloudflare proxy (orange cloud) for the `vpsRecord` A record (usually false to keep SSH reachable via direct DNS).";
        };

        name = lib.mkOption {
          type = lib.types.str;
          default = "vps.${cfg.cloudflare.zone or ""}";
          description = "FQDN for the VPS A record (defaults to vps.<zone>).";
          example = "vps.mundus.in";
        };
      };

      environmentFile = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = cloudflareCredentialsFile;
        description = "Env file containing CLOUDFLARE_DNS_API_TOKEN (usually from homelab.secrets.cloudflare).";
      };

      autoSync = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Periodically sync records via a systemd timer in addition to syncing at boot.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = (!cfg.cloudflare.enable) || (cfg.cloudflare.zone != null);
        message = "homelab.serviceRegistry.cloudflare.zone must be set when Cloudflare sync is enabled.";
      }
      {
        assertion = (!cfg.cloudflare.enable) || (cfg.cloudflare.address != null);
        message = "homelab.serviceRegistry.cloudflare.address must be set when Cloudflare sync is enabled.";
      }
      {
        assertion = (!cfg.cloudflare.enable) || (cfg.cloudflare.environmentFile != null);
        message = "homelab.serviceRegistry.cloudflare.environmentFile must be set when Cloudflare sync is enabled.";
      }
      {
        assertion =
          (!cfg.cloudflare.enable)
          || (servicesForCloudflare != [])
          || (cfg.cloudflare.vpsRecord.enable);
        message = "homelab.serviceRegistry.cloudflare.enable is true, but no records would be managed (no public services and vpsRecord disabled).";
      }
    ];

    homelab.serviceRegistry.publicHosts = map (s: s.host) (builtins.filter (s: s.exposure == "public") servicesList);
    homelab.serviceRegistry.vpnHosts = map (s: s.host) (builtins.filter (s: s.exposure == "vpn") servicesList);
    homelab.serviceRegistry.lanHosts = map (s: s.host) (builtins.filter (s: s.exposure == "lan") servicesList);

    homelab.router.dns.aRecords = lib.mkIf (cfg.lanDns.enable && (config.homelab.router.dns.enable or false)) (lib.mkAfter (
      map
      (s: {
        name = s.host;
        address = cfg.lanDns.address;
      })
      servicesForLanDns
    ));

    systemd.services.cloudflare-dns-sync = lib.mkIf cfg.cloudflare.enable {
      description = "Sync service registry DNS A records to Cloudflare";
      wants = ["network-online.target"];
      after = ["network-online.target"];
      wantedBy = ["multi-user.target"];

      serviceConfig = {
        Type = "oneshot";
        EnvironmentFile = cfg.cloudflare.environmentFile;
        WorkingDirectory = "/tmp";
      };

      path = [
        pkgs.curl
        pkgs.jq
        pkgs.coreutils
        pkgs.gnugrep
      ];

      script = ''
        set -euo pipefail

        if [ -z "''${CLOUDFLARE_DNS_API_TOKEN:-}" ]; then
          echo "CLOUDFLARE_DNS_API_TOKEN is not set (check environmentFile)" >&2
          exit 1
        fi

        api="https://api.cloudflare.com/client/v4"
        zone_name=${lib.escapeShellArg cfg.cloudflare.zone}

        zone_id="$(
          curl -fsS \
            -H "Authorization: Bearer $CLOUDFLARE_DNS_API_TOKEN" \
            -H "Content-Type: application/json" \
            "$api/zones?name=$zone_name&status=active" \
          | jq -r '.result[0].id // empty'
        )"

        if [ -z "$zone_id" ]; then
          echo "Could not find active Cloudflare zone id for: $zone_name" >&2
          exit 1
        fi

        records='${cloudflareRecordsJson}'

        echo "$records" | jq -c '.[]' | while read -r rec; do
          name="$(echo "$rec" | jq -r '.name')"
          type="$(echo "$rec" | jq -r '.type')"
          content="$(echo "$rec" | jq -r '.content')"
          ttl="$(echo "$rec" | jq -r '.ttl')"
          proxied="$(echo "$rec" | jq -r '.proxied')"

          existing_id="$(
            curl -fsS \
              -H "Authorization: Bearer $CLOUDFLARE_DNS_API_TOKEN" \
              -H "Content-Type: application/json" \
              "$api/zones/$zone_id/dns_records?type=$type&name=$name" \
            | jq -r '.result[0].id // empty'
          )"

          payload="$(jq -n \
            --arg type "$type" \
            --arg name "$name" \
            --arg content "$content" \
            --argjson ttl "$ttl" \
            --argjson proxied "$proxied" \
            '{type:$type,name:$name,content:$content,ttl:$ttl,proxied:$proxied}'
          )"

          if [ -n "$existing_id" ]; then
            curl -fsS -X PUT \
              -H "Authorization: Bearer $CLOUDFLARE_DNS_API_TOKEN" \
              -H "Content-Type: application/json" \
              --data "$payload" \
              "$api/zones/$zone_id/dns_records/$existing_id" \
              >/dev/null
            echo "Updated: $name ($type) -> $content"
          else
            curl -fsS -X POST \
              -H "Authorization: Bearer $CLOUDFLARE_DNS_API_TOKEN" \
              -H "Content-Type: application/json" \
              --data "$payload" \
              "$api/zones/$zone_id/dns_records" \
              >/dev/null
            echo "Created: $name ($type) -> $content"
          fi
        done
      '';
    };

    systemd.timers.cloudflare-dns-sync = lib.mkIf (cfg.cloudflare.enable && cfg.cloudflare.autoSync) {
      description = "Periodic Cloudflare DNS sync for service registry";
      wantedBy = ["timers.target"];
      timerConfig = {
        OnBootSec = "2m";
        OnUnitActiveSec = "30m";
        RandomizedDelaySec = "3m";
        Persistent = true;
      };
    };

    # Also trigger a sync on each `nixos-rebuild switch` activation.
    system.activationScripts.cloudflare-dns-sync = lib.mkIf cfg.cloudflare.enable ''
      if [ -x /run/current-system/sw/bin/systemctl ]; then
        /run/current-system/sw/bin/systemctl start cloudflare-dns-sync.service >/dev/null 2>&1 || true
      fi
    '';
  };
}
