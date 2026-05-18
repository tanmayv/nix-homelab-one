{
  config,
  home-manager-core,
  lib,
  pkgs,
  ...
}: let
  agentRegistryPort = 8097;
  runAgentRegistry = pkgs.writeShellScriptBin "run-agent-registry" ''
    exec ${pkgs.python3}/bin/python3 ${../../source-code/agent-registry-patched/server.py} "$@"
  '';
in {
  assertions = [
    {
      assertion = !(builtins.elem agentRegistryPort config.homelab.aiFirewall.lanTcpPorts);
      message = "agent-registry binds 0.0.0.0 with auth disabled; do not expose port 8097 via homelab.aiFirewall.lanTcpPorts.";
    }
    {
      assertion = !(builtins.elem agentRegistryPort config.homelab.aiFirewall.vpnTcpPorts);
      message = "agent-registry binds 0.0.0.0 with auth disabled; do not expose port 8097 via homelab.aiFirewall.vpnTcpPorts.";
    }
    {
      assertion = !(builtins.elem agentRegistryPort config.homelab.firewall.extraLanTcpPorts);
      message = "agent-registry binds 0.0.0.0 with auth disabled; do not expose port 8097 via homelab.firewall.extraLanTcpPorts.";
    }
    {
      assertion = !(builtins.elem agentRegistryPort config.homelab.firewall.extraVpnTcpPorts);
      message = "agent-registry binds 0.0.0.0 with auth disabled; do not expose port 8097 via homelab.firewall.extraVpnTcpPorts.";
    }
    {
      assertion = !(builtins.elem agentRegistryPort config.homelab.firewall.extraUpstreamTcpPorts);
      message = "agent-registry binds 0.0.0.0 with auth disabled; do not expose port 8097 via homelab.firewall.extraUpstreamTcpPorts.";
    }
  ];

  environment.systemPackages = [runAgentRegistry];

  systemd.services.agent-registry = {
    description = "Agent registry for cross-host agent discovery and delivery";
    after = ["network-online.target"];
    wants = ["network-online.target"];
    wantedBy = ["multi-user.target"];
    serviceConfig = {
      DynamicUser = true;
      StateDirectory = "agent-registry";
      ExecStart = toString (pkgs.writeShellScript "agent-registry-start" ''
        set -euo pipefail
        export AGENT_REGISTRY_AUTH=false
        export AGENT_REGISTRY_PORT=${toString agentRegistryPort}
        export AGENT_REGISTRY_STATE_PATH="$STATE_DIRECTORY/state.json"
        exec ${runAgentRegistry}/bin/run-agent-registry
      '');
      Restart = "always";
      RestartSec = "5s";
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectControlGroups = true;
      RestrictAddressFamilies = ["AF_UNIX" "AF_INET" "AF_INET6"];
    };
  };
}
