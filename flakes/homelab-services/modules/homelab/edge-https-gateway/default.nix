{
  config,
  lib,
  ...
}: let
  cfg = config.homelab.edgeHttpsGateway;
in {
  options.homelab.edgeHttpsGateway = {
    enable = lib.mkEnableOption "VPS TCP gateway for remote HTTP/HTTPS over WireGuard";

    upstreamHost = lib.mkOption {
      type = lib.types.str;
      default = "10.80.0.2";
      description = "Upstream host (typically the homelab WireGuard IP) to forward to.";
    };

    upstreamHttpPort = lib.mkOption {
      type = lib.types.port;
      default = 80;
      description = "Upstream HTTP port.";
    };

    upstreamHttpsPort = lib.mkOption {
      type = lib.types.port;
      default = 443;
      description = "Upstream HTTPS port.";
    };

    listenHttpPort = lib.mkOption {
      type = lib.types.port;
      default = 80;
      description = "Public HTTP port to listen on.";
    };

    listenHttpsPort = lib.mkOption {
      type = lib.types.port;
      default = 443;
      description = "Public HTTPS port to listen on.";
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Open listenHttpPort/listenHttpsPort via homelab.edgeFirewall when enabled.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.nginx.enable = true;

    services.nginx.streamConfig = ''
      upstream homelab_http {
        server ${cfg.upstreamHost}:${toString cfg.upstreamHttpPort};
      }

      upstream homelab_https {
        server ${cfg.upstreamHost}:${toString cfg.upstreamHttpsPort};
      }

      server {
        listen ${toString cfg.listenHttpPort};
        proxy_pass homelab_http;
      }

      server {
        listen ${toString cfg.listenHttpsPort};
        proxy_pass homelab_https;
      }
    '';

    homelab.edgeFirewall.extraAllowedTcpPorts = lib.mkIf (config.homelab.edgeFirewall.enable && cfg.openFirewall) (
      lib.mkAfter [
        cfg.listenHttpPort
        cfg.listenHttpsPort
      ]
    );
  };
}
