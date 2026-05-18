{
  pkgs,
  home-manager-core,
  config,
  lib,
  ...
}: let
  agentRegistryCanaryPort = 18091;
  nfcMusicProxyPython = pkgs.python3.withPackages (ps: [ps.aiohttp]);
  runNfcMusicProxyRealCanary = pkgs.writeShellScriptBin "run-nfc-music-proxy-real-canary" ''
    exec ${nfcMusicProxyPython}/bin/python3 ${../../../source-code/nfc-music-proxy/proxy.py} "$@"
  '';
  runAgentRegistryCanary = pkgs.writeShellScriptBin "run-agent-registry-canary" ''
    exec ${pkgs.python3}/bin/python3 ${home-manager-core}/agent-registry/server.py "$@"
  '';
in {
  assertions = [
    {
      assertion = !(builtins.elem agentRegistryCanaryPort config.homelab.aiFirewall.lanTcpPorts);
      message = "agent-registry canary binds 0.0.0.0 with auth disabled; do not expose port 18091 via homelab.aiFirewall.lanTcpPorts.";
    }
    {
      assertion = !(builtins.elem agentRegistryCanaryPort config.homelab.aiFirewall.vpnTcpPorts);
      message = "agent-registry canary binds 0.0.0.0 with auth disabled; do not expose port 18091 via homelab.aiFirewall.vpnTcpPorts.";
    }
    {
      assertion = !(builtins.elem agentRegistryCanaryPort config.homelab.firewall.extraLanTcpPorts);
      message = "agent-registry canary binds 0.0.0.0 with auth disabled; do not expose port 18091 via homelab.firewall.extraLanTcpPorts.";
    }
    {
      assertion = !(builtins.elem agentRegistryCanaryPort config.homelab.firewall.extraVpnTcpPorts);
      message = "agent-registry canary binds 0.0.0.0 with auth disabled; do not expose port 18091 via homelab.firewall.extraVpnTcpPorts.";
    }
    {
      assertion = !(builtins.elem agentRegistryCanaryPort config.homelab.firewall.extraUpstreamTcpPorts);
      message = "agent-registry canary binds 0.0.0.0 with auth disabled; do not expose port 18091 via homelab.firewall.extraUpstreamTcpPorts.";
    }
  ];

  environment.systemPackages = [
    runNfcMusicProxyRealCanary
    runAgentRegistryCanary
  ];

  # First real dawnstar canary: low-risk because it has no runtime secrets.
  homelab.extensionsPrototype = {
    enable = true;
    instanceId = "agent-registry-canary";
    registryFile = ../../../extensions/sources.json;
    instancesDir = ../../../extensions/instances;
    packMetadataFile = ../../../extensions/packs/agent-registry/metadata.json;
    irFile = ../../../extensions/ir/agent-registry-canary.json;
  };

  # Keep the existing LAN reverse proxy active for all current services and let
  # the canary publish through the same path; do not expose the raw 18091 port.
  homelab.services.integrations.proxy.enable = lib.mkForce true;
}
