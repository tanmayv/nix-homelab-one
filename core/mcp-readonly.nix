{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.homelab.core.mcp.readOnly;

  runtimeConfig = builtins.toJSON {
    bindAddress = cfg.bindAddress;
    port = cfg.port;
    controlPlaneBaseUrl = cfg.controlPlane.baseUrl;
    controlPlaneTokenFile = cfg.controlPlane.tokenFile;
    redactUpstreams = cfg.redactUpstreams;
    allowedTools = cfg.allowedTools;
  };
in {
  options.homelab.core.mcp.readOnly = {
    enable = lib.mkEnableOption "read-only MCP facade for the homelab control plane";

    bindAddress = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Listen address for the MCP read-only facade.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 9091;
      description = "Listen port for the MCP read-only facade.";
    };

    controlPlane = {
      baseUrl = lib.mkOption {
        type = lib.types.str;
        default = "http://127.0.0.1:9080";
        description = "Base URL for the backing homelab control-plane API.";
      };

      tokenFile = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Optional runtime token file used for control-plane API calls.";
      };
    };

    redactUpstreams = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Whether to hide service upstream URLs from MCP service inventory results.";
    };

    allowedTools = lib.mkOption {
      type = lib.types.listOf (lib.types.enum [
        "get_status"
        "list_services"
        "list_secret_requests"
        "get_deployd_status"
        "get_deployd_health"
        "get_service_logs"
      ]);
      default = [
        "get_status"
        "list_services"
        "list_secret_requests"
        "get_deployd_status"
        "get_deployd_health"
      ];
      description = "Allowlisted read-only MCP tools exposed by the facade.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.etc."homelab-mcp-readonly/config.json".text = runtimeConfig;

    systemd.services.homelab-mcp-readonly = {
      description = "Homelab read-only MCP facade";
      wantedBy = ["multi-user.target"];
      after = ["network-online.target" "homelab-control-plane.service"];
      wants = ["network-online.target" "homelab-control-plane.service"];
      restartTriggers = [config.environment.etc."homelab-mcp-readonly/config.json".source];
      startLimitIntervalSec = 60;
      startLimitBurst = 20;
      serviceConfig = {
        Type = "simple";
        ExecStart = "${pkgs.python3}/bin/python3 ${./mcp-readonly.py} --config /etc/homelab-mcp-readonly/config.json";
        Restart = "always";
        RestartSec = "3s";
        DynamicUser = true;
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        PrivateDevices = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectControlGroups = true;
        RestrictAddressFamilies = ["AF_UNIX" "AF_INET" "AF_INET6"];
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        RestrictRealtime = true;
        SystemCallArchitectures = "native";
      };
    };
  };
}
