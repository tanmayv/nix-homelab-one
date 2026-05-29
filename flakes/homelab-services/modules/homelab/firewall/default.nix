{
  config,
  lib,
  ...
}: let
  cfg = config.homelab.firewall;
  router = config.homelab.router;
  wireguardEnabled = config.homelab.wireguard.enable or false;
  wgInterface = config.homelab.wireguard.interfaceName or "wg0";
  nftSet = values: "{ ${lib.concatMapStringsSep ", " toString values} }";
  nftStringSet = values: "{ ${lib.concatMapStringsSep ", " (v: ''"${v}"'') values} }";
in {
  options.homelab.firewall = {
    enable = lib.mkEnableOption "nftables firewall + NAT for homelab router";

    upstreamInterface = lib.mkOption {
      type = lib.types.str;
      default = router.upstreamInterface;
      description = "Upstream interface name (defaults to homelab.router.upstreamInterface).";
    };

    upstreamCidr = lib.mkOption {
      type = lib.types.str;
      default = router.upstreamCidr;
      description = "Upstream CIDR allowed to access services on this box.";
    };

    lanInterface = lib.mkOption {
      type = lib.types.str;
      default = router.lanBridge;
      description = "LAN interface name (defaults to homelab.router.lanBridge).";
    };

    lanCidr = lib.mkOption {
      type = lib.types.str;
      default = router.lanCidr;
      description = "LAN CIDR (defaults to homelab.router.lanCidr).";
    };

    enableNat = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Masquerade traffic from LAN to upstream.";
    };

    allowSsh = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Allow SSH (22/tcp) from upstream and LAN networks.";
    };

    extraLanTcpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [];
      description = "Extra TCP ports to allow from the LAN CIDR.";
    };

    extraLanUdpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [];
      description = "Extra UDP ports to allow from the LAN CIDR.";
    };

    extraUpstreamTcpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [];
      description = "Extra TCP ports to allow from the upstream CIDR.";
    };

    extraUpstreamUdpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [];
      description = "Extra UDP ports to allow from the upstream CIDR.";
    };

    vpnCidr = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional VPN CIDR (e.g. WireGuard) allowed to access selected services on this box.";
      example = "10.80.0.0/24";
    };

    vpnCidrs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = lib.optional (cfg.vpnCidr != null) cfg.vpnCidr;
      description = "VPN CIDRs allowed to access selected services. Defaults to vpnCidr for compatibility.";
      example = ["10.80.0.0/24" "100.64.0.0/10"];
    };

    vpnInterfaces = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = lib.optional wireguardEnabled wgInterface;
      description = "VPN interface names allowed to forward into LAN. Defaults to the WireGuard interface when WireGuard is enabled.";
      example = ["wg0" "tailscale0"];
    };

    extraVpnTcpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [];
      description = "Extra TCP ports to allow from vpnCidrs.";
    };

    extraVpnUdpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [];
      description = "Extra UDP ports to allow from vpnCidrs.";
    };

    enableLanTrafficAccounting = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Track per-LAN-IP byte counters in nftables for dashboard throughput reporting.";
    };
  };

  config = lib.mkIf cfg.enable {
    networking.firewall.enable = lib.mkDefault false;
    networking.nftables.enable = true;

    networking.nftables.ruleset = let
      lanExtraTcpRule = lib.optionalString (cfg.extraLanTcpPorts != []) ''
        ip saddr ${cfg.lanCidr} tcp dport { ${lib.concatMapStringsSep ", " toString cfg.extraLanTcpPorts} } accept
      '';
      lanExtraUdpRule = lib.optionalString (cfg.extraLanUdpPorts != []) ''
        ip saddr ${cfg.lanCidr} udp dport { ${lib.concatMapStringsSep ", " toString cfg.extraLanUdpPorts} } accept
      '';
      upstreamExtraTcpRule = lib.optionalString (cfg.extraUpstreamTcpPorts != []) ''
        ip saddr ${cfg.upstreamCidr} tcp dport { ${lib.concatMapStringsSep ", " toString cfg.extraUpstreamTcpPorts} } accept
      '';
      upstreamExtraUdpRule = lib.optionalString (cfg.extraUpstreamUdpPorts != []) ''
        ip saddr ${cfg.upstreamCidr} udp dport { ${lib.concatMapStringsSep ", " toString cfg.extraUpstreamUdpPorts} } accept
      '';
      vpnSourceCidrs = lib.unique cfg.vpnCidrs;
      vpnInterfaces = lib.unique cfg.vpnInterfaces;
      vpnSourceSet = nftSet vpnSourceCidrs;
      vpnInterfaceSet = nftStringSet vpnInterfaces;
      hasVpnSources = vpnSourceCidrs != [];
      hasVpnForwarding = hasVpnSources && vpnInterfaces != [];
      vpnExtraTcpRule = lib.optionalString (hasVpnSources && cfg.extraVpnTcpPorts != []) ''
        ip saddr ${vpnSourceSet} tcp dport { ${lib.concatMapStringsSep ", " toString cfg.extraVpnTcpPorts} } accept
      '';
      vpnExtraUdpRule = lib.optionalString (hasVpnSources && cfg.extraVpnUdpPorts != []) ''
        ip saddr ${vpnSourceSet} udp dport { ${lib.concatMapStringsSep ", " toString cfg.extraVpnUdpPorts} } accept
      '';
      vpnForwardRules = lib.optionalString hasVpnForwarding ''
        # VPN -> LAN (e.g. roaming clients reaching NAS/services on 10.27.0.0/24)
        iifname ${vpnInterfaceSet} oifname "${cfg.lanInterface}" ip saddr ${vpnSourceSet} ip daddr ${cfg.lanCidr} accept
      '';
      natRules = lib.optionalString cfg.enableNat ''
        table ip nat {
          chain postrouting {
            type nat hook postrouting priority srcnat; policy accept;
            oifname "${cfg.upstreamInterface}" ip saddr ${cfg.lanCidr} masquerade
          }
        }
      '';
      lanTrafficAccountingRules = lib.optionalString cfg.enableLanTrafficAccounting ''
        table inet homelab_accounting {
          set lan_upload_v4 {
            type ipv4_addr
            size 65535
            flags dynamic
            counter
          }

          set lan_download_v4 {
            type ipv4_addr
            size 65535
            flags dynamic
            counter
          }

          chain input_accounting {
            type filter hook input priority 100; policy accept;
            iifname "${cfg.lanInterface}" ip saddr ${cfg.lanCidr} update @lan_upload_v4 { ip saddr }
          }

          chain output_accounting {
            type filter hook output priority 100; policy accept;
            oifname "${cfg.lanInterface}" ip daddr ${cfg.lanCidr} update @lan_download_v4 { ip daddr }
          }

          chain forward_accounting {
            type filter hook forward priority 100; policy accept;
            iifname "${cfg.lanInterface}" ip saddr ${cfg.lanCidr} update @lan_upload_v4 { ip saddr }
            oifname "${cfg.lanInterface}" ip daddr ${cfg.lanCidr} update @lan_download_v4 { ip daddr }
          }
        }
      '';
    in ''
      table inet filter {
        chain input {
          type filter hook input priority 0; policy drop;

          iifname "lo" accept
          ct state established,related accept

          ip protocol icmp accept
          ip protocol igmp accept

          # IPv6 is required by Matter. Allow ICMPv6/MLD so link-local IPv6,
          # neighbor discovery, and multicast group membership work on LANs.
          ip6 nexthdr ipv6-icmp accept

          # Matter discovery uses mDNS over IPv6 multicast (ff02::fb:5353).
          iifname { "${cfg.lanInterface}", "${cfg.upstreamInterface}" } ip6 daddr ff02::fb udp dport 5353 accept

          # DHCP (LAN only)
          iifname "${cfg.lanInterface}" udp dport 67 accept
          iifname "${cfg.lanInterface}" udp dport 68 accept

          # DNS (LAN + upstream + optional VPN)
          ip saddr { ${cfg.lanCidr}, ${cfg.upstreamCidr}${lib.optionalString hasVpnSources ", ${lib.concatStringsSep ", " vpnSourceCidrs}"} } udp dport 53 accept
          ip saddr { ${cfg.lanCidr}, ${cfg.upstreamCidr}${lib.optionalString hasVpnSources ", ${lib.concatStringsSep ", " vpnSourceCidrs}"} } tcp dport 53 accept

          # Home Assistant
          ip saddr { ${cfg.lanCidr}, ${cfg.upstreamCidr} } tcp dport 8123 accept

          ${lib.optionalString cfg.allowSsh ''
        ip saddr { ${cfg.lanCidr}, ${cfg.upstreamCidr} } tcp dport 22 accept
      ''}

          ${lanExtraTcpRule}
          ${lanExtraUdpRule}
          ${upstreamExtraTcpRule}
          ${upstreamExtraUdpRule}
          ${vpnExtraTcpRule}
          ${vpnExtraUdpRule}
        }

        chain forward {
          type filter hook forward priority 0; policy drop;

          ct state established,related accept

          # LAN -> upstream internet
          iifname "${cfg.lanInterface}" oifname "${cfg.upstreamInterface}" accept

          # Upstream -> LAN (to reach 10.27.0.0/24 from 192.168.0.0/24)
          iifname "${cfg.upstreamInterface}" oifname "${cfg.lanInterface}" ip saddr ${cfg.upstreamCidr} ip daddr ${cfg.lanCidr} accept

          ${vpnForwardRules}
        }
      }

      ${natRules}

      ${lanTrafficAccountingRules}
    '';
  };
}
