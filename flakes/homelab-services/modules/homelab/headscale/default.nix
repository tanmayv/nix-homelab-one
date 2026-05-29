{
  config,
  lib,
  ...
}: let
  cfg = config.homelab.headscale;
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
      default = "https://${cfg.publicHost}";
      description = "External Headscale server URL advertised to clients.";
    };

    baseDomain = lib.mkOption {
      type = lib.types.str;
      default = "tailnet.mundus.in";
      description = "MagicDNS/base domain for Headscale-managed nodes.";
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
      description = "Whether to open the Headscale listen port directly. Prefer reverse proxy publication.";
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

      extraUpFlags = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Additional flags passed to tailscale up.";
      };
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      services.headscale = {
        enable = true;
        address = cfg.listenAddress;
        port = cfg.port;
        settings = {
          server_url = cfg.serverUrl;
          dns = {
            base_domain = cfg.baseDomain;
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
