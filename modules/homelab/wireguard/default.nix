{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.homelab.wireguard;
in {
  options.homelab.wireguard = {
    enable = lib.mkEnableOption "WireGuard VPN interface";

    interfaceName = lib.mkOption {
      type = lib.types.str;
      default = "wg0";
      description = "WireGuard interface name.";
    };

    address = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "IP addresses (with CIDR) assigned to the interface.";
      example = ["10.80.0.1/24"];
    };

    listenPort = lib.mkOption {
      type = lib.types.port;
      default = 51820;
      description = "UDP port WireGuard listens on.";
    };

    privateKeyFile = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/wireguard/${cfg.interfaceName}.key";
      description = "Path to the WireGuard private key file (created/managed out-of-band).";
    };

    peers = lib.mkOption {
      type = with lib.types;
        listOf (submodule {
          options = {
            publicKey = lib.mkOption {
              type = str;
              description = "Peer public key.";
            };
            allowedIPs = lib.mkOption {
              type = listOf str;
              default = [];
              description = "Allowed IPs routed to this peer.";
            };
            endpoint = lib.mkOption {
              type = nullOr str;
              default = null;
              description = "Optional endpoint in host:port form.";
            };
            persistentKeepalive = lib.mkOption {
              type = nullOr int;
              default = 25;
              description = "Persistent keepalive in seconds (set to null to disable).";
            };
          };
        });
      default = [];
      description = "WireGuard peers.";
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Open the listenPort in the firewall.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [pkgs.wireguard-tools];

    # Use wg-quick units instead of systemd-networkd wireguard integration.
    # This avoids hard dependencies on credentials at `systemd-networkd` startup.
    networking.wg-quick.interfaces.${cfg.interfaceName} = {
      inherit (cfg) address listenPort privateKeyFile;
      peers =
        map (p: {
          inherit (p) publicKey allowedIPs;
          endpoint = p.endpoint;
          persistentKeepalive = p.persistentKeepalive;
        })
        cfg.peers;
    };

    networking.firewall.allowedUDPPorts = lib.mkIf cfg.openFirewall [cfg.listenPort];
  };
}
