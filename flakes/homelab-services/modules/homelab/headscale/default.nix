{
  config,
  lib,
  options,
  ...
}: let
  cfg = config.homelab.headscale;
  cloudflareCredentialsFile =
    if (config.homelab.secrets.enable or false) && (config.homelab.secrets.cloudflare.enable or false)
    then config.homelab.secrets.cloudflare.credentialsFile
    else null;
  optionExists = path: lib.hasAttrByPath path options;
in {
  options.homelab.headscale = {
    enable = lib.mkEnableOption "Headscale coordination server for the homelab tailnet";

    publicHost = lib.mkOption {
      type = lib.types.str;
      default = "headscale.mundus.in";
      description = "Public hostname used by Tailscale clients to reach Headscale.";
    };

    serverUrl = lib.mkOption {
      type = lib.types.str;
      default =
        if cfg.publication.mode == "dedicated-tls-port"
        then "https://${cfg.publicHost}:${toString cfg.publication.dedicatedTlsPort}"
        else "https://${cfg.publicHost}";
      description = "External Headscale server URL advertised to clients.";
    };

    publication = {
      mode = lib.mkOption {
        type = lib.types.enum ["none" "dedicated-tls-port" "sni-stream"];
        default = "none";
        description = "Documentation/planning selector for publishing Headscale. This module does not mutate VPS 80/443 forwarding.";
      };

      dedicatedTlsPort = lib.mkOption {
        type = lib.types.port;
        default = 8443;
        description = "Temporary dedicated public TLS port for the simple-first publication model.";
      };

      openFirewall = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Open only the dedicated public TLS port via homelab.edgeFirewall when dedicated-tls-port publication is enabled.";
      };

      acme = {
        enable = lib.mkEnableOption "ACME DNS-01 certificate for Headscale publication";

        email = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "ACME account email. Required when publication ACME is enabled.";
        };

        dnsProvider = lib.mkOption {
          type = lib.types.enum ["cloudflare"];
          default = "cloudflare";
          description = "DNS provider for ACME DNS-01 challenges.";
        };

        environmentFile = lib.mkOption {
          type = lib.types.nullOr lib.types.path;
          default =
            if cfg.publication.acme.dnsProvider == "cloudflare"
            then cloudflareCredentialsFile
            else null;
          description = "Path to DNS provider credentials for ACME DNS-01. Keep contents out of git.";
        };

        dnsResolver = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "1.1.1.1:53";
          description = "Optional resolver for ACME DNS-01 propagation checks.";
        };
      };
    };

    baseDomain = lib.mkOption {
      type = lib.types.str;
      default = "tailnet.mundus.in";
      description = "MagicDNS/base domain for Headscale-managed nodes.";
    };

    dnsNameservers = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = ["1.1.1.1" "9.9.9.9"];
      description = "Global DNS resolvers advertised in Headscale DNS settings.";
    };

    stateDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/headscale";
      description = "Persistent Headscale state directory.";
    };

    tailnetCidr = lib.mkOption {
      type = lib.types.str;
      default = "100.64.0.0/10";
      description = "IPv4 tailnet CIDR allocated by Headscale/Tailscale.";
    };

    listenAddress = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Address where the Headscale HTTP service listens.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 8085;
      description = "Port where the Headscale HTTP service listens.";
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether to open the Headscale listen port directly. Defaults to false; prefer reviewed reverse proxy publication instead of broad direct exposure.";
    };

    allowDirectPublicFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Explicit review acknowledgement for binding Headscale on all interfaces while opening its port directly.";
    };

    client = {
      enable = lib.mkEnableOption "Tailscale client on this host for the Headscale tailnet";

      interfaceName = lib.mkOption {
        type = lib.types.str;
        default = "tailscale0";
        description = "Tailscale network interface name.";
      };

      authKeyFile = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Runtime path containing a Headscale/Tailscale preauth key. The file contents must be managed out-of-band.";
      };

      requireAuthKeyFile = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Require authKeyFile when the client is enabled, for unattended and reproducible host joins.";
      };

      extraUpFlags = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Additional flags passed to tailscale up.";
      };
    };
  };

  config = lib.mkMerge [
    {
      assertions = [
        {
          assertion = !(cfg.client.enable && cfg.client.requireAuthKeyFile && cfg.client.authKeyFile == null);
          message = "homelab.headscale.client.enable requires client.authKeyFile by default; set requireAuthKeyFile = false only for a reviewed interactive join.";
        }
        {
          assertion = !(cfg.enable && cfg.openFirewall && cfg.listenAddress == "0.0.0.0" && !cfg.allowDirectPublicFirewall);
          message = "homelab.headscale refuses broad direct firewall exposure by default; use reviewed reverse proxy publication or set allowDirectPublicFirewall = true after review.";
        }
        {
          assertion = cfg.publication.mode != "dedicated-tls-port" || cfg.enable;
          message = "homelab.headscale.publication.mode = dedicated-tls-port requires homelab.headscale.enable = true.";
        }
        {
          assertion = (!cfg.publication.acme.enable) || (cfg.publication.acme.email != null);
          message = "homelab.headscale.publication.acme.email must be set when publication ACME is enabled.";
        }
        {
          assertion = (!cfg.publication.acme.enable) || (cfg.publication.acme.environmentFile != null);
          message = "homelab.headscale.publication.acme.environmentFile must be set when publication ACME is enabled.";
        }
      ];
    }

    (lib.mkIf cfg.enable {
      services.headscale = {
        enable = true;
        address = cfg.listenAddress;
        port = cfg.port;
        settings = {
          server_url = cfg.serverUrl;
          dns = {
            base_domain = cfg.baseDomain;
            nameservers.global = cfg.dnsNameservers;
          };
          prefixes = {
            v4 = cfg.tailnetCidr;
          };
          database = {
            type = "sqlite3";
            sqlite.path = "${cfg.stateDir}/db.sqlite";
          };
        };
      };

      systemd.tmpfiles.rules = [
        "d ${cfg.stateDir} 0700 headscale headscale - -"
      ];

      networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall [cfg.port];
    })

    (lib.mkIf (cfg.enable && cfg.publication.mode == "dedicated-tls-port") {
      services.nginx = {
        enable = true;
        recommendedProxySettings = true;
        recommendedTlsSettings = true;
        virtualHosts.${cfg.publicHost} = {
          enableACME = cfg.publication.acme.enable;
          forceSSL = false;
          onlySSL = true;
          listen = [
            {
              addr = "0.0.0.0";
              port = cfg.publication.dedicatedTlsPort;
              ssl = true;
            }
            {
              addr = "[::]";
              port = cfg.publication.dedicatedTlsPort;
              ssl = true;
            }
          ];
          locations."/" = {
            proxyPass = "http://${cfg.listenAddress}:${toString cfg.port}";
            proxyWebsockets = true;
          };
        };
      };

      security.acme = lib.mkIf cfg.publication.acme.enable {
        acceptTerms = true;
        defaults.email = cfg.publication.acme.email;
        defaults.dnsResolver = cfg.publication.acme.dnsResolver;
        certs.${cfg.publicHost} = {
          dnsProvider = cfg.publication.acme.dnsProvider;
          webroot = null;
          environmentFile = cfg.publication.acme.environmentFile;
        };
      };
    })

    (lib.optionalAttrs (optionExists ["homelab" "edgeFirewall" "extraAllowedTcpPorts"]) {
      homelab.edgeFirewall.extraAllowedTcpPorts = lib.mkIf (cfg.enable && cfg.publication.mode == "dedicated-tls-port" && cfg.publication.openFirewall && (config.homelab.edgeFirewall.enable or false)) (lib.mkAfter [
        cfg.publication.dedicatedTlsPort
      ]);
    })

    (lib.mkIf cfg.client.enable {
      services.tailscale = {
        enable = true;
        interfaceName = cfg.client.interfaceName;
        authKeyFile = lib.mkIf (cfg.client.authKeyFile != null) cfg.client.authKeyFile;
        extraUpFlags =
          [
            "--login-server=${cfg.serverUrl}"
          ]
          ++ cfg.client.extraUpFlags;
      };
    })
  ];
}
