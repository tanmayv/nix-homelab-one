{
  config,
  lib,
  ...
}: let
  cfg = config.homelab.lanHttpsProxy;
  router = config.homelab.router;
  lanIp = lib.head (lib.splitString "/" router.lanAddress);
  cloudflareCredentialsFile =
    if (config.homelab.secrets.enable or false) && (config.homelab.secrets.cloudflare.enable or false)
    then config.homelab.secrets.cloudflare.credentialsFile
    else null;
  domainZones = config.homelab.core.domains.zones or {};
  zoneNames = lib.sort (a: b: (builtins.stringLength a) > (builtins.stringLength b)) (lib.attrNames domainZones);
  hostInZone = host: zone: host == zone || lib.hasSuffix ".${zone}" host;
  zoneForHost = host: let
    matches = builtins.filter (zone: hostInZone host zone) zoneNames;
  in
    if matches == [] then null else lib.head matches;
  acmeEnvironmentFileFor = host: let
    zone = zoneForHost host;
    zoneEnvironmentFile =
      if zone == null
      then null
      else domainZones.${zone}.acmeCredentialsFile or null;
  in
    if zoneEnvironmentFile != null
    then zoneEnvironmentFile
    else cfg.acme.environmentFile;
  acmeVhosts = lib.filterAttrs (_: v: v.enableACME) cfg.vhosts;
  acmeVhostsMissingEnvironmentFile = lib.attrNames (lib.filterAttrs (_: v: v.acme.environmentFile == null) acmeVhosts);
in {
  imports = [
    (
      lib.mkRenamedOptionModule
      ["homelab" "lanHttpsProxy" "acme" "credentialsFile"]
      ["homelab" "lanHttpsProxy" "acme" "environmentFile"]
    )
  ];

  options.homelab.lanHttpsProxy = {
    enable = lib.mkEnableOption "HTTPS reverse proxy for homelab services (nginx today; HAProxy later)";

    provider = lib.mkOption {
      type = lib.types.enum ["nginx" "haproxy"];
      default = "nginx";
      description = "Reverse proxy implementation to use.";
    };

    acme = {
      enable = lib.mkEnableOption "ACME (Let's Encrypt) certificates for proxy vhosts";

      email = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "ACME account email. Required when ACME is enabled.";
      };

      dnsProvider = lib.mkOption {
        type = lib.types.enum ["cloudflare"];
        default = "cloudflare";
        description = "DNS provider for ACME DNS-01 challenges.";
      };

      environmentFile = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default =
          if cfg.acme.dnsProvider == "cloudflare"
          then cloudflareCredentialsFile
          else null;
        description = "Path to a file containing DNS provider credentials as environment variables (keep this out of git).";
      };

      dnsResolver = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "1.1.1.1:53";
        description = ''
          Optional resolver (host:port) to use for recursive DNS lookups during ACME DNS-01.
          Useful when local split-horizon DNS interferes with zone discovery/propagation checks.
        '';
      };
    };

    openFirewall = {
      lan = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Allow 80/443 from the LAN CIDR (via homelab.firewall).";
      };

      upstream = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Allow 80/443 from the upstream CIDR (via homelab.firewall).";
      };

      vpn = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Allow 80/443 from vpnCidr when set (via homelab.firewall).";
      };
    };

    publishDns = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Publish proxy vhosts into the local dnsmasq zone (homelab.router.dns).";
      };

      address = lib.mkOption {
        type = lib.types.str;
        default = lanIp;
        description = "IPv4 address to publish for proxy vhosts (e.g. 10.27.0.1 or 192.168.0.200).";
      };
    };

    vhosts = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({name, ...}: {
        options = {
          host = lib.mkOption {
            type = lib.types.str;
            default = name;
            description = "Hostname for this vhost (defaults to the attrset key).";
          };

          upstream = lib.mkOption {
            type = lib.types.str;
            example = "http://10.27.0.2:8123";
            description = "Upstream URL to proxy to.";
          };

          websockets = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Enable WebSocket proxying for this vhost.";
          };

          enableACME = lib.mkOption {
            type = lib.types.bool;
            default = cfg.acme.enable;
            description = "Issue/renew a certificate for this vhost via ACME.";
          };

          forceSSL = lib.mkOption {
            type = lib.types.bool;
            default = cfg.acme.enable;
            description = "Redirect HTTP to HTTPS (requires ACME or manual cert configuration).";
          };

          publishDns = lib.mkOption {
            type = lib.types.bool;
            default = cfg.publishDns.enable;
            description = "Whether to publish this vhost to local dnsmasq.";
          };

          extraNginxConfig = lib.mkOption {
            type = lib.types.lines;
            default = "";
            description = "Extra nginx config appended to the vhost.";
          };

          acme = {
            environmentFile = lib.mkOption {
              type = lib.types.nullOr lib.types.path;
              default = acmeEnvironmentFileFor name;
              description = "Per-vhost ACME DNS provider credential file. Defaults to the matching homelab.core.domains zone acmeCredentialsFile, then the global lanHttpsProxy ACME environmentFile.";
            };
          };
        };
      }));
      default = {};
      description = "Reverse-proxied vhosts keyed by hostname.";
      example = lib.literalExpression ''
        {
          "home-assistant.mundus.in" = {
            upstream = "http://10.27.0.2:8123";
            websockets = true;
          };
        }
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.provider != "haproxy";
        message = "homelab.lanHttpsProxy: provider=haproxy is not implemented yet (use provider=nginx).";
      }
      {
        assertion = (!cfg.acme.enable) || (cfg.acme.email != null);
        message = "homelab.lanHttpsProxy.acme.email must be set when ACME is enabled.";
      }
      {
        assertion = (!cfg.acme.enable) || (acmeVhostsMissingEnvironmentFile == []);
        message = "homelab.lanHttpsProxy ACME vhosts need a per-zone/per-vhost acme.environmentFile or global homelab.lanHttpsProxy.acme.environmentFile: ${lib.concatStringsSep ", " acmeVhostsMissingEnvironmentFile}";
      }
    ];

    # Nginx should run in the host namespace so it can listen on upstream + LAN IPs.
    homelab.netns.runNginx = lib.mkDefault false;

    services.nginx = lib.mkIf (cfg.provider == "nginx") {
      enable = true;
      recommendedProxySettings = true;
      recommendedTlsSettings = true;
      recommendedGzipSettings = true;
      virtualHosts =
        lib.mapAttrs
        (_: v: {
          enableACME = v.enableACME;
          forceSSL = v.forceSSL;
          locations."/" = {
            proxyPass = v.upstream;
            proxyWebsockets = v.websockets;
          };
          extraConfig = v.extraNginxConfig;
        })
        cfg.vhosts;
    };

    security.acme = lib.mkIf cfg.acme.enable {
      acceptTerms = true;
      defaults.email = cfg.acme.email;
      defaults.dnsResolver = cfg.acme.dnsResolver;
      certs =
        lib.mapAttrs
        (_: v: {
          dnsProvider = cfg.acme.dnsProvider;
          webroot = null;
          environmentFile = v.acme.environmentFile;
        })
        acmeVhosts;
    };

    homelab.firewall.extraLanTcpPorts =
      lib.mkIf (config.homelab.firewall.enable && cfg.openFirewall.lan) (lib.mkAfter [80 443]);
    homelab.firewall.extraUpstreamTcpPorts =
      lib.mkIf (config.homelab.firewall.enable && cfg.openFirewall.upstream) (lib.mkAfter [80 443]);
    homelab.firewall.extraVpnTcpPorts = lib.mkIf (config.homelab.firewall.enable && cfg.openFirewall.vpn && (config.homelab.firewall.vpnCidr != null)) (lib.mkAfter [
      80
      443
    ]);

    homelab.router.dns.aRecords = lib.mkIf (router.dns.enable && cfg.publishDns.enable) (lib.mkAfter (
      map
      (v: {
        name = v.host;
        address = cfg.publishDns.address;
      })
      (lib.attrValues (lib.filterAttrs (_: v: v.publishDns) cfg.vhosts))
    ));
  };
}
