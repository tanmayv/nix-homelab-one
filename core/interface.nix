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
    homelab.deployd.enable = lib.mkOverride 0 true;
    homelab.deployd.socketPath = lib.mkOverride 0 "/run/homelab-deployd.sock";

    assertions = [
      {
        assertion = config.homelab.deployd.enable;
        message = "core/interface.nix: homelab.deployd must remain enabled.";
      }
      {
        assertion = config.systemd.services ? "homelab-deployd";
        message = "core/interface.nix: homelab-deployd.service must exist.";
      }
      {
        assertion = config.systemd.services ? "homelab-deployd-reconcile";
        message = "core/interface.nix: homelab-deployd-reconcile.service must exist.";
      }
    ];

    homelab.firewall.extraLanTcpPorts = lib.mkAfter config.homelab.aiFirewall.lanTcpPorts;
    homelab.firewall.extraLanUdpPorts = lib.mkAfter config.homelab.aiFirewall.lanUdpPorts;
    homelab.firewall.extraVpnTcpPorts = lib.mkAfter config.homelab.aiFirewall.vpnTcpPorts;
    homelab.firewall.extraVpnUdpPorts = lib.mkAfter config.homelab.aiFirewall.vpnUdpPorts;
  };
}
