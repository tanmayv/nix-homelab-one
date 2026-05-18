{
  config,
  lib,
  ...
}: {
  options.homelab.aiFirewall = {
    lanTcpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [];
      description = "Additional LAN TCP ports requested by AI-managed services.";
    };

    lanUdpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [];
      description = "Additional LAN UDP ports requested by AI-managed services.";
    };

    vpnTcpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [];
      description = "Additional VPN TCP ports requested by AI-managed services.";
    };

    vpnUdpPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [];
      description = "Additional VPN UDP ports requested by AI-managed services.";
    };
  };

  config = {
    homelab.firewall.extraLanTcpPorts = lib.mkAfter config.homelab.extension.firewallRequests.lanTcpPorts;
    homelab.firewall.extraLanUdpPorts = lib.mkAfter config.homelab.extension.firewallRequests.lanUdpPorts;
    homelab.firewall.extraVpnTcpPorts = lib.mkAfter config.homelab.extension.firewallRequests.vpnTcpPorts;
    homelab.firewall.extraVpnUdpPorts = lib.mkAfter config.homelab.extension.firewallRequests.vpnUdpPorts;
  };
}
