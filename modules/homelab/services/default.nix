{
  config,
  lib,
  ...
}: let
  cfg = config.homelab.services;

  servicesList = lib.attrValues cfg.services;
in {
  options.homelab.services = {
    enable = lib.mkEnableOption "Single-entry service definitions (vhost + DNS + exposure)";

    services = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({name, ...}: {
        options = {
          host = lib.mkOption {
            type = lib.types.str;
            default = name;
            description = "Service hostname (defaults to the attrset key).";
          };

          exposure = lib.mkOption {
            type = lib.types.enum ["lan" "vpn" "public"];
            default = "lan";
            description = "Exposure category used for DNS publishing and policy grouping.";
          };

          upstream = lib.mkOption {
            type = lib.types.str;
            example = "http://10.27.0.2:8123";
            description = "Upstream URL for the reverse proxy.";
          };

          websockets = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Enable WebSocket proxying for this vhost.";
          };

          enableACME = lib.mkOption {
            type = lib.types.bool;
            default = config.homelab.lanHttpsProxy.acme.enable or false;
            description = "Issue/renew a certificate for this vhost via ACME.";
          };

          forceSSL = lib.mkOption {
            type = lib.types.bool;
            default = config.homelab.lanHttpsProxy.acme.enable or false;
            description = "Redirect HTTP to HTTPS (requires ACME or manual cert configuration).";
          };

          extraNginxConfig = lib.mkOption {
            type = lib.types.lines;
            default = "";
            description = "Extra nginx config appended to the vhost.";
          };

          publishLanDns = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Publish this hostname into LAN dnsmasq (via homelab.serviceRegistry).";
          };
        };
      }));
      default = {};
      description = "Service definitions keyed by hostname.";
    };
  };

  config = lib.mkIf cfg.enable {
    homelab.lanHttpsProxy.enable = lib.mkDefault true;

    # Avoid double-publishing from lanHttpsProxy; use serviceRegistry as the
    # single source of truth for DNS.
    homelab.lanHttpsProxy.publishDns.enable = lib.mkDefault false;

    homelab.lanHttpsProxy.vhosts = lib.mkMerge [
      (lib.genAttrs (map (s: s.host) servicesList) (host: {}))
      (lib.listToAttrs (map (s: {
          name = s.host;
          value = {
            host = s.host;
            upstream = s.upstream;
            websockets = s.websockets;
            enableACME = s.enableACME;
            forceSSL = s.forceSSL;
            publishDns = false;
            extraNginxConfig = s.extraNginxConfig;
          };
        })
        servicesList))
    ];

    homelab.serviceRegistry.enable = lib.mkDefault true;
    homelab.serviceRegistry.services = lib.mkMerge [
      (lib.genAttrs (map (s: s.host) servicesList) (host: {}))
      (lib.listToAttrs (map (s: {
          name = s.host;
          value = {
            host = s.host;
            exposure = s.exposure;
            dns.lan.enable = s.publishLanDns;
            # internalHost/port are informational; leave null unless explicitly set elsewhere.
          };
        })
        servicesList))
    ];
  };
}
