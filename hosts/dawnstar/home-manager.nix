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
      assertion = !(builtins.elem trackerSidecarPort config.homelab.aiFirewall.lanTcpPorts);
      message = "agent-tracker sidecar binds 0.0.0.0; do not expose port 19876 via homelab.aiFirewall.lanTcpPorts.";
    }
    {
      assertion = !(builtins.elem trackerSidecarPort config.homelab.aiFirewall.vpnTcpPorts);
      message = "agent-tracker sidecar binds 0.0.0.0; do not expose port 19876 via homelab.aiFirewall.vpnTcpPorts.";
    }
    {
      assertion = !(builtins.elem trackerSidecarPort config.homelab.firewall.extraLanTcpPorts);
      message = "agent-tracker sidecar binds 0.0.0.0; do not expose port 19876 via homelab.firewall.extraLanTcpPorts.";
    }
    {
      assertion = !(builtins.elem trackerSidecarPort config.homelab.firewall.extraVpnTcpPorts);
      message = "agent-tracker sidecar binds 0.0.0.0; do not expose port 19876 via homelab.firewall.extraVpnTcpPorts.";
    }
    {
      assertion = !(builtins.elem trackerSidecarPort config.homelab.firewall.extraUpstreamTcpPorts);
      message = "agent-tracker sidecar binds 0.0.0.0; do not expose port 19876 via homelab.firewall.extraUpstreamTcpPorts.";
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
