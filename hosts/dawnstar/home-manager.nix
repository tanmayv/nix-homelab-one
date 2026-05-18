{
  config,
  home-manager-core,
  home-manager-extensions,
  inputs,
  ...
}: let
  trackerSidecarPort = 19876;
in {
  assertions = [
    {
      assertion = !(builtins.elem trackerSidecarPort config.homelab.extension.firewallRequests.lanTcpPorts);
      message = "agent-tracker sidecar binds 0.0.0.0; do not expose port 19876 via homelab.extension.firewallRequests.lanTcpPorts.";
    }
    {
      assertion = !(builtins.elem trackerSidecarPort config.homelab.extension.firewallRequests.vpnTcpPorts);
      message = "agent-tracker sidecar binds 0.0.0.0; do not expose port 19876 via homelab.extension.firewallRequests.vpnTcpPorts.";
    }
    {
      assertion = !(builtins.elem trackerSidecarPort config.homelab.core.network.firewall.extraLanTcpPorts);
      message = "agent-tracker sidecar binds 0.0.0.0; do not expose port 19876 via homelab.core.network.firewall.extraLanTcpPorts.";
    }
    {
      assertion = !(builtins.elem trackerSidecarPort config.homelab.core.network.firewall.extraVpnTcpPorts);
      message = "agent-tracker sidecar binds 0.0.0.0; do not expose port 19876 via homelab.core.network.firewall.extraVpnTcpPorts.";
    }
    {
      assertion = !(builtins.elem trackerSidecarPort config.homelab.core.network.firewall.extraUpstreamTcpPorts);
      message = "agent-tracker sidecar binds 0.0.0.0; do not expose port 19876 via homelab.core.network.firewall.extraUpstreamTcpPorts.";
    }
  ];

  home-manager.useGlobalPkgs = true;
  home-manager.useUserPackages = true;
  home-manager.backupFileExtension = "hm-bak";
  home-manager.extraSpecialArgs = {
    inherit home-manager-core home-manager-extensions inputs;
    userSettings = import ./home-settings.nix;
  };

  home-manager.users.tanmay = import ./home.nix;
}
