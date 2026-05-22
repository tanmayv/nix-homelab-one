{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.homelab.core.mcp.extensions;

  runtimeConfig = builtins.toJSON {
    bindAddress = cfg.bindAddress;
    port = cfg.port;
    controlPlaneBaseUrl = cfg.controlPlane.baseUrl;
    allowedTools = cfg.allowedTools;
  };
in {
  options.homelab.core.mcp.extensions = {
    enable = lib.mkEnableOption "write-capable MCP facade for bounded extension proposals";

    bindAddress = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Listen address for the extension MCP facade.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 9092;
      description = "Listen port for the extension MCP facade.";
    };

    controlPlane.baseUrl = lib.mkOption {
      type = lib.types.str;
      default = "http://127.0.0.1:9080";
      description = "Base URL for the backing homelab control-plane API.";
    };

    allowedTools = lib.mkOption {
      type = lib.types.listOf (lib.types.enum [
        "list_extension_sources"
        "list_extension_packs"
        "list_extension_requests"
        "get_extension_request"
        "propose_extension_instance"
        "validate_extension_instance"
        "request_extension_deploy"
        "approve_extension_request"
        "confirm_extension_deploy"
        "rollback_extension_deploy"
      ]);
      default = [
        "list_extension_sources"
        "list_extension_packs"
        "list_extension_requests"
        "get_extension_request"
        "propose_extension_instance"
        "validate_extension_instance"
        "approve_extension_request"
        "request_extension_deploy"
        "confirm_extension_deploy"
        "rollback_extension_deploy"
      ];
      description = "Allowlisted MCP tools for bounded extension proposal and deployd candidate lifecycle workflow. No restart/shell/switch/SSH tools are included.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.etc."homelab-mcp-extensions/config.json".text = runtimeConfig;

    systemd.services.homelab-mcp-extensions = {
      description = "Homelab extension MCP proposal facade";
      wantedBy = ["multi-user.target"];
      after = ["network-online.target" "homelab-control-plane.service"];
      wants = ["network-online.target" "homelab-control-plane.service"];
      restartTriggers = [config.environment.etc."homelab-mcp-extensions/config.json".source];
      serviceConfig = {
        Type = "simple";
        ExecStart = "${pkgs.python3}/bin/python3 ${./mcp-extensions.py} --config /etc/homelab-mcp-extensions/config.json";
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
