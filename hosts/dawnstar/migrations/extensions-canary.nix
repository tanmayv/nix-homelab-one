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
    exec ${pkgs.python3}/bin/python3 ${home-manager-core}/agent-registry/server.py "$@"
  '';
in {
  assertions = [
    {
      assertion = !(builtins.elem agentRegistryCanaryPort config.homelab.extension.firewallRequests.lanTcpPorts);
      message = "agent-registry canary binds 0.0.0.0 with auth disabled; do not expose port 18091 via homelab.extension.firewallRequests.lanTcpPorts.";
    }
    {
      assertion = !(builtins.elem agentRegistryCanaryPort config.homelab.extension.firewallRequests.vpnTcpPorts);
      message = "agent-registry canary binds 0.0.0.0 with auth disabled; do not expose port 18091 via homelab.extension.firewallRequests.vpnTcpPorts.";
    }
    {
      assertion = !(builtins.elem agentRegistryCanaryPort config.homelab.core.network.firewall.extraLanTcpPorts);
      message = "agent-registry canary binds 0.0.0.0 with auth disabled; do not expose port 18091 via homelab.core.network.firewall.extraLanTcpPorts.";
    }
    {
      assertion = !(builtins.elem agentRegistryCanaryPort config.homelab.core.network.firewall.extraVpnTcpPorts);
      message = "agent-registry canary binds 0.0.0.0 with auth disabled; do not expose port 18091 via homelab.core.network.firewall.extraVpnTcpPorts.";
    }
    {
      assertion = !(builtins.elem agentRegistryCanaryPort config.homelab.core.network.firewall.extraUpstreamTcpPorts);
      message = "agent-registry canary binds 0.0.0.0 with auth disabled; do not expose port 18091 via homelab.core.network.firewall.extraUpstreamTcpPorts.";
    }
    {
      assertion = !(builtins.elem nfcMusicProxyCanaryPort config.homelab.extension.firewallRequests.lanTcpPorts);
      message = "nfc-music-proxy canary should stay behind reverse-proxy metadata; do not expose raw port 18090 via homelab.extension.firewallRequests.lanTcpPorts.";
    }
    {
      assertion = !(builtins.elem nfcMusicProxyCanaryPort config.homelab.extension.firewallRequests.vpnTcpPorts);
      message = "nfc-music-proxy canary should stay behind reverse-proxy metadata; do not expose raw port 18090 via homelab.extension.firewallRequests.vpnTcpPorts.";
    }
    {
      assertion = !(builtins.elem nfcMusicProxyCanaryPort config.homelab.core.network.firewall.extraLanTcpPorts);
      message = "nfc-music-proxy canary should stay behind reverse-proxy metadata; do not expose raw port 18090 via homelab.core.network.firewall.extraLanTcpPorts.";
    }
    {
      assertion = !(builtins.elem nfcMusicProxyCanaryPort config.homelab.core.network.firewall.extraVpnTcpPorts);
      message = "nfc-music-proxy canary should stay behind reverse-proxy metadata; do not expose raw port 18090 via homelab.core.network.firewall.extraVpnTcpPorts.";
    }
    {
      assertion = !(builtins.elem nfcMusicProxyCanaryPort config.homelab.core.network.firewall.extraUpstreamTcpPorts);
      message = "nfc-music-proxy canary should stay behind reverse-proxy metadata; do not expose raw port 18090 via homelab.core.network.firewall.extraUpstreamTcpPorts.";
    }
  ];

  environment.systemPackages = [
    runNfcMusicProxyRealCanary
    runAgentRegistryCanary
  ];

  homelab.core.secrets.requests.nfc-music-proxy-canary-token = {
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
  homelab.extensionsPrototype.enable = true;
  homelab.extension.prototype.instanceId = "nfc-music-proxy-canary";
  homelab.extension.prototype.registryFile = ../../../extensions/sources.json;
  homelab.extension.prototype.instancesDir = ../../../extensions/instances;
  homelab.extension.prototype.packMetadataFile = ../../../extensions/packs/nfc-music-proxy/metadata.json;
  homelab.extension.prototype.irFile = ../../../extensions/ir/nfc-music-proxy-canary.json;

  # Keep the existing LAN reverse proxy active for all current services and let
  # the canary publish through the same path; do not expose raw canary ports.
  homelab.services.integrations.proxy.enable = lib.mkForce true;
}
