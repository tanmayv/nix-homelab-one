{
  config,
  lib,
  ...
}: let
  cfg = config.homelab.router;
  lanIp = lib.head (lib.splitString "/" cfg.lanAddress);
in {
  options.homelab.router = {
    enable = lib.mkEnableOption "homelab routing and LAN bridge";

    upstreamInterface = lib.mkOption {
      type = lib.types.str;
      default = "eth0";
      description = "Interface connected to the upstream home-router network (192.168.0.0/24).";
    };

    upstreamAddress = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "192.168.0.100/24";
      description = "Optional static IPv4 address (CIDR) for the upstream interface. When set, disables DHCP on upstream.";
    };

    upstreamGateway = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "192.168.0.1";
      description = "Default IPv4 gateway for the upstream interface (required when upstreamAddress is set).";
    };

    upstreamCidr = lib.mkOption {
      type = lib.types.str;
      default = "192.168.0.0/24";
      description = "CIDR of the upstream network (used by firewall/DNS allowlists).";
    };

    lanInterfaces = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = ["eth1" "eth2" "eth3"];
      description = "Interfaces bridged into the internal LAN.";
    };

    lanBridge = lib.mkOption {
      type = lib.types.str;
      default = "br-lan";
      description = "Linux bridge name for the internal LAN.";
    };

    lanAddress = lib.mkOption {
      type = lib.types.str;
      default = "10.27.0.1/24";
      description = "Static IPv4 address (CIDR) for the internal LAN bridge.";
    };

    lanCidr = lib.mkOption {
      type = lib.types.str;
      default = "10.27.0.0/24";
      description = "CIDR of the internal LAN (used by firewall allowlists/NAT).";
    };

    domain = lib.mkOption {
      type = lib.types.str;
      default = "mundus.in";
      description = "Local DNS domain used for homelab services.";
    };

    dhcp = {
      enable = lib.mkEnableOption "DHCP server on the LAN bridge";

      rangeStart = lib.mkOption {
        type = lib.types.str;
        default = "10.27.0.100";
        description = "Start of the DHCP range on the LAN.";
      };

      rangeEnd = lib.mkOption {
        type = lib.types.str;
        default = "10.27.0.250";
        description = "End of the DHCP range on the LAN.";
      };

      leaseTime = lib.mkOption {
        type = lib.types.str;
        default = "12h";
        description = "DHCP lease time.";
      };

      staticLeases = lib.mkOption {
        type = lib.types.listOf (lib.types.submodule ({...}: {
          options = {
            mac = lib.mkOption {
              type = lib.types.str;
              description = "Client MAC address.";
              example = "6c:bf:b5:03:99:57";
            };
            hostname = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Optional hostname to hand out with the DHCP lease.";
              example = "nas";
            };
            address = lib.mkOption {
              type = lib.types.str;
              description = "Static IPv4 address to hand out.";
              example = "10.27.0.10";
            };
            leaseTime = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = "infinite";
              description = "Optional lease duration for this static lease.";
            };
          };
        }));
        default = [];
        description = "Static DHCP leases served on the LAN bridge.";
      };
    };

    dns = {
      enable = lib.mkEnableOption "DNS resolver for LAN and upstream networks";

      listenOnVpn = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Also listen on the WireGuard interface (when enabled) so VPN clients can use this DNS server.";
      };

      upstreamServers = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = ["8.8.8.8"];
        description = "Upstream DNS servers used as fallback resolvers.";
      };

      aRecords = lib.mkOption {
        type = lib.types.listOf (lib.types.submodule ({...}: {
          options = {
            name = lib.mkOption {type = lib.types.str;};
            address = lib.mkOption {type = lib.types.str;};
          };
        }));
        default = [];
        description = "Extra DNS A records served by the resolver (name should be FQDN).";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.upstreamAddress == null || cfg.upstreamGateway != null;
        message = "homelab.router.upstreamGateway must be set when homelab.router.upstreamAddress is set.";
      }
    ];

    networking.useNetworkd = lib.mkDefault true;
    networking.useDHCP = lib.mkDefault false;

    boot.kernel.sysctl."net.ipv4.ip_forward" = true;

    systemd.network.enable = true;
    # This machine may have disconnected LAN ports/APs; don't block boot/switch waiting for "online".
    systemd.network.wait-online.enable = lib.mkDefault false;

    systemd.network.netdevs."10-${cfg.lanBridge}" = {
      netdevConfig = {
        Name = cfg.lanBridge;
        Kind = "bridge";
      };
    };

    systemd.network.networks = lib.mkMerge [
      {
        "10-upstream" = {
          matchConfig.Name = cfg.upstreamInterface;
          networkConfig = {
            DHCP = lib.mkIf (cfg.upstreamAddress == null) "ipv4";
            IPv6AcceptRA = false;
            Gateway = lib.mkIf (cfg.upstreamAddress != null) cfg.upstreamGateway;
          };
          address = lib.mkIf (cfg.upstreamAddress != null) [cfg.upstreamAddress];
          dhcpV4Config = lib.mkIf (cfg.upstreamAddress == null) {
            UseDNS = false;
          };
        };

        "20-${cfg.lanBridge}" = {
          matchConfig.Name = cfg.lanBridge;
          address = [cfg.lanAddress];
          networkConfig = {
            IPv6AcceptRA = false;
          };
        };
      }
      (lib.listToAttrs (map
        (iface: {
          name = "15-lan-${iface}";
          value = {
            matchConfig.Name = iface;
            networkConfig.Bridge = cfg.lanBridge;
            linkConfig.RequiredForOnline = false;
          };
        })
        cfg.lanInterfaces))
    ];

    # Use the local dnsmasq instance for this machine's own DNS. LAN clients
    # should still use the LAN IP (handed out via DHCP).
    networking.nameservers = lib.mkDefault (
      if cfg.dns.enable
      then ["127.0.0.1"]
      else [lanIp]
    );

    # Ensure systemd-resolved (and thus most local apps, including browsers)
    # routes DNS queries to the local dnsmasq instead of an upstream resolver.
    services.resolved.enable = lib.mkDefault true;
    services.resolved.settings.Resolve = lib.mkIf cfg.dns.enable {
      DNS = ["127.0.0.1"];
      Domains = ["~."];
    };

    services.dnsmasq = lib.mkIf (cfg.dhcp.enable || cfg.dns.enable) {
      enable = true;
      resolveLocalQueries = false;
      settings =
        {
          domain = cfg.domain;
          local = "/${cfg.domain}/";
          expand-hosts = true;
          domain-needed = true;
          bogus-priv = true;
          bind-dynamic = true;
          interface =
            [
              cfg.lanBridge
              cfg.upstreamInterface
            ]
            ++ lib.optionals
            (
              cfg.dns.listenOnVpn
              && (config.homelab.wireguard.enable or false)
              && ((config.homelab.wireguard.interfaceName or "") != "")
            )
            [config.homelab.wireguard.interfaceName];
          no-dhcp-interface = cfg.upstreamInterface;
          dhcp-authoritative = true;
          no-resolv = true;
        }
        // lib.optionalAttrs cfg.dns.enable {
          server = cfg.dns.upstreamServers;
          address = map (r: "/${r.name}/${r.address}") cfg.dns.aRecords;
        }
        // lib.optionalAttrs cfg.dhcp.enable {
          dhcp-range = ["${cfg.lanBridge},${cfg.dhcp.rangeStart},${cfg.dhcp.rangeEnd},${cfg.dhcp.leaseTime}"];
          dhcp-option = [
            "${cfg.lanBridge},option:router,${lanIp}"
            "${cfg.lanBridge},option:dns-server,${lanIp}"
            "${cfg.lanBridge},option:domain-name,${cfg.domain}"
            "${cfg.lanBridge},option:domain-search,${cfg.domain}"
          ];
          dhcp-host = map (lease:
            lib.concatStringsSep "," (
              [lease.mac]
              ++ lib.optional (lease.hostname != null) lease.hostname
              ++ [lease.address]
              ++ lib.optional (lease.leaseTime != null) lease.leaseTime
            ))
          cfg.dhcp.staticLeases;
        };
    };
  };
}
