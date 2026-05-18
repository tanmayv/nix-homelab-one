{
  config,
  home-manager-core,
  home-manager-extensions,
  inputs,
  lib,
  pkgs,
  ...
}: let
  trackerSidecarPort = 19876;
  patchedAgentTrackerFiles = pkgs.stdenv.mkDerivation {
    name = "agent-tracker-patched-files";
    src = ../../source-code/agent-tracker-patched;
    installPhase = ''
      mkdir -p $out
      cp -r $src/* $out/
    '';
  };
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

  home-manager.users.tanmay = {
    imports = [./home.nix];

    systemd.user.services.agent-tracker.Service.ExecStart = lib.mkForce
      "${pkgs.python3}/bin/python3 ${patchedAgentTrackerFiles}/agent-tracker.py";
  };
}
