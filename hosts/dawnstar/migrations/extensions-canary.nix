{
  pkgs,
  home-manager-core,
  config,
  lib,
  ...
}: let
  agentRegistryCanaryPort = 18091;
  nfcMusicProxyCanaryPort = 18090;
  nfcMusicProxyPython = pkgs.python3.withPackages (ps: [ps.aiohttp]);
  runNfcMusicProxyRealCanary = pkgs.writeShellScriptBin "run-nfc-music-proxy-real-canary" ''
    exec ${nfcMusicProxyPython}/bin/python3 ${../../../source-code/nfc-music-proxy/proxy.py} "$@"
  '';
  runAgentRegistryCanary = pkgs.writeShellScriptBin "run-agent-registry-canary" ''
    exec ${pkgs.python3}/bin/python3 ${../../../source-code/agent-registry-patched/server.py} "$@"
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
    {
      assertion = !(builtins.elem nfcMusicProxyCanaryPort config.homelab.aiFirewall.lanTcpPorts);
      message = "nfc-music-proxy canary should stay behind reverse-proxy metadata; do not expose raw port 18090 via homelab.aiFirewall.lanTcpPorts.";
    }
    {
      assertion = !(builtins.elem nfcMusicProxyCanaryPort config.homelab.aiFirewall.vpnTcpPorts);
      message = "nfc-music-proxy canary should stay behind reverse-proxy metadata; do not expose raw port 18090 via homelab.aiFirewall.vpnTcpPorts.";
    }
    {
      assertion = !(builtins.elem nfcMusicProxyCanaryPort config.homelab.firewall.extraLanTcpPorts);
      message = "nfc-music-proxy canary should stay behind reverse-proxy metadata; do not expose raw port 18090 via homelab.firewall.extraLanTcpPorts.";
    }
    {
      assertion = !(builtins.elem nfcMusicProxyCanaryPort config.homelab.firewall.extraVpnTcpPorts);
      message = "nfc-music-proxy canary should stay behind reverse-proxy metadata; do not expose raw port 18090 via homelab.firewall.extraVpnTcpPorts.";
    }
    {
      assertion = !(builtins.elem nfcMusicProxyCanaryPort config.homelab.firewall.extraUpstreamTcpPorts);
      message = "nfc-music-proxy canary should stay behind reverse-proxy metadata; do not expose raw port 18090 via homelab.firewall.extraUpstreamTcpPorts.";
    }
  ];

  environment.systemPackages = [
    runNfcMusicProxyRealCanary
    runAgentRegistryCanary
  ];

  homelab.aiSecrets.requests.nfc-music-proxy-canary-token = {
    app = "nfc-music-proxy";
    key = "proxy_token";
    owner = "root";
    group = "root";
    mode = "0400";
    path = "/run/secrets/nfc-music-proxy-canary-token";
    restartUnits = [];
    description = "canary runtime alias for the existing nfc proxy token";
  };

  # Next prepared extension canary: real secreted service migration while the
  # stable handwritten nfc-music-proxy.service remains untouched.
  homelab.extensionsPrototype = {
    enable = true;
    instanceId = "nfc-music-proxy-canary";
    registryFile = ../../../extensions/sources.json;
    instancesDir = ../../../extensions/instances;
    packMetadataFile = ../../../extensions/packs/nfc-music-proxy/metadata.json;
    irFile = ../../../extensions/ir/nfc-music-proxy-canary.json;
  };

  # Keep the existing LAN reverse proxy active for all current services and let
  # the canary publish through the same path; do not expose raw canary ports.
  homelab.services.integrations.proxy.enable = lib.mkForce true;
}
