{
  config,
  home-manager-core,
  lib,
  pkgs,
  ...
}: let
  registryInstances = {
    agent-registry = {
      port = 8097;
      description = "Agent registry for cross-host agent discovery and delivery";
    };
    agent-registry-shub = {
      port = 18101;
      description = "Public Broccoli Comms agent registry for Shub";
    };
    agent-registry-aakash = {
      port = 18102;
      description = "Public Broccoli Comms agent registry for Aakash";
    };
  };

  broccoliCommsSource = home-manager-core.inputs.broccoli-comms;
  broccoliComms = broccoliCommsSource.packages.${pkgs.system}.broccoliComms;

  portAssertionsFor = name: instance:
    map (check: {
      assertion = !(builtins.elem instance.port check.ports);
      message = "${name} is proxied via nginx only; do not expose loopback registry port ${toString instance.port} via ${check.name}.";
    }) [
      {
        name = "homelab.extension.firewallRequests.lanTcpPorts";
        ports = config.homelab.extension.firewallRequests.lanTcpPorts;
      }
      {
        name = "homelab.extension.firewallRequests.vpnTcpPorts";
        ports = config.homelab.extension.firewallRequests.vpnTcpPorts;
      }
      {
        name = "homelab.core.network.firewall.extraLanTcpPorts";
        ports = config.homelab.core.network.firewall.extraLanTcpPorts;
      }
      {
        name = "homelab.core.network.firewall.extraVpnTcpPorts";
        ports = config.homelab.core.network.firewall.extraVpnTcpPorts;
      }
      {
        name = "homelab.core.network.firewall.extraUpstreamTcpPorts";
        ports = config.homelab.core.network.firewall.extraUpstreamTcpPorts;
      }
    ];

  mkAgentRegistryService = name: instance: {
    description = instance.description;
    after = ["network-online.target"];
    wants = ["network-online.target"];
    wantedBy = ["multi-user.target"];
    serviceConfig = {
      DynamicUser = true;
      StateDirectory = name;
      RuntimeDirectory = name;
      ExecStart = toString (pkgs.writeShellScript "${name}-start" ''
        set -euo pipefail
        export HOME="$STATE_DIRECTORY"
        export XDG_RUNTIME_DIR="$RUNTIME_DIRECTORY"
        export XDG_CACHE_HOME="$STATE_DIRECTORY/cache-home"
        export XDG_CONFIG_HOME="$STATE_DIRECTORY/config-home"
        export BROCCOLI_COMMS_RUNTIME_DIR="$RUNTIME_DIRECTORY"
        export BROCCOLI_COMMS_CACHE_DIR="$XDG_CACHE_HOME/broccoli-comms"
        export BROCCOLI_COMMS_CONFIG_DIR="$XDG_CONFIG_HOME/broccoli-comms"
        mkdir -p "$BROCCOLI_COMMS_CACHE_DIR" "$BROCCOLI_COMMS_CONFIG_DIR"
        cat >"$BROCCOLI_COMMS_CONFIG_DIR/config.toml" <<EOF
[tracker]
registry_host = "127.0.0.1"
registry_port = ${toString instance.port}

[registry]
auth_enabled = false

[paths]
registry_state = "$STATE_DIRECTORY/state.json"
EOF
        # TODO: enable registry auth/scopes before treating these endpoints as trusted.
        exec ${pkgs.python3}/bin/python3 ${broccoliCommsSource}/agent-registry/server.py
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
in {
  assertions = lib.flatten (lib.mapAttrsToList portAssertionsFor registryInstances);

  environment.systemPackages = [broccoliComms];

  systemd.services = lib.mapAttrs mkAgentRegistryService registryInstances;
}
