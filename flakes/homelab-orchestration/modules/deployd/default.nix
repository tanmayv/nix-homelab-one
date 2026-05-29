{self}: {
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.homelab.deployd;
  lanInterface =
    if (config.homelab.router.enable or false)
    then config.homelab.router.lanBridge
    else null;
  upstreamInterface =
    if (config.homelab.router.enable or false)
    then config.homelab.router.upstreamInterface
    else null;
  ingressServices = lib.optionals (config.services.nginx.enable or false) ["nginx.service"];
  routerServices = lib.optionals (config.services.dnsmasq.enable or false) ["dnsmasq.service"];
  vpnServices =
    lib.optionals (config.homelab.wireguard.enable or false) ["wg-quick-${config.homelab.wireguard.interfaceName}.service"]
    ++ lib.optionals (config.homelab.headscale.enable or false) ["headscale.service"]
    ++ lib.optionals (config.homelab.headscale.client.enable or false) ["tailscaled.service"];
  appServices =
    lib.optionals (config.services.home-assistant.enable or false) ["home-assistant.service"]
    ++ lib.optionals (config.services.mosquitto.enable or false) ["mosquitto.service"]
    ++ lib.optionals (config.services.ttyd.enable or false) ["ttyd.service"]
    ++ lib.optionals ((config.systemd.services.ha-status-page or null) != null) ["ha-status-page.service"];
  ingressPortsDefault = lib.unique (
    lib.optionals ((config.services.nginx.enable or false) && ((config.services.nginx.defaultHTTPListenPort or 80) != null)) [
      (config.services.nginx.defaultHTTPListenPort or 80)
    ]
    ++ lib.optionals (config.homelab.lanHttpsProxy.enable or false) [443]
  );
  ingressPorts =
    if cfg.ingressPorts != null
    then cfg.ingressPorts
    else ingressPortsDefault;
  deploydBin = "${self.packages.${pkgs.system}.deployd}/bin/homelab-deployd";
  healthcheckBin = "${self.packages.${pkgs.system}.healthcheck}/bin/homelab-healthcheck";
  rollbackHelperBin = "${self.packages.${pkgs.system}.rollback-helper}/bin/homelab-rollback-helper";
  configJson = builtins.toJSON {
    stateDir = cfg.stateDir;
    socketPath = cfg.socketPath;
    confirmationTimeout = cfg.confirmationTimeout;
    autoConfirm = cfg.autoConfirm;
    allowedFlakePaths = cfg.allowedFlakePaths;
    healthProfiles = cfg.healthProfiles;
    verifyAttempts = cfg.verifyAttempts;
    verifyPollIntervalSeconds = cfg.verifyPollIntervalSeconds;
    switchMode = cfg.switchMode;
    hostName = cfg.hostName;
    commands = {
      deployd = deploydBin;
      healthcheck = healthcheckBin;
      rollbackHelper = rollbackHelperBin;
      nixosRebuild = "${pkgs.nixos-rebuild}/bin/nixos-rebuild";
      python = "${pkgs.python3}/bin/python";
      sh = "${pkgs.bash}/bin/sh";
      ss = "${pkgs.iproute2}/bin/ss";
      tail = "${pkgs.coreutils}/bin/tail";
      systemctl = "${pkgs.systemd}/bin/systemctl";
      ip = "${pkgs.iproute2}/bin/ip";
    };
    health = {
      lanInterface = lanInterface;
      upstreamInterface = upstreamInterface;
      requiredServices = {
        base = [];
        router = routerServices;
        ingress = ingressServices;
        vpn = vpnServices;
        services = appServices;
      };
      ingressPorts = ingressPorts;
    };
  };
in {
  options.homelab.deployd = {
    enable = lib.mkEnableOption "host-local deployment supervisor with confirm-or-rollback semantics";

    hostName = lib.mkOption {
      type = lib.types.str;
      default = config.networking.hostName;
      description = "Default flake host name used by homelab-deployd deploy commands.";
    };

    stateDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/homelab-deployd";
      description = "Persistent state directory.";
    };

    socketPath = lib.mkOption {
      type = lib.types.str;
      default = "/run/homelab-deployd.sock";
      description = "Reserved for future local socket API.";
    };

    confirmationTimeout = lib.mkOption {
      type = lib.types.str;
      default = "10m";
      description = "Default confirmation timeout for candidate deployments.";
    };

    autoConfirm = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Automatically confirm a candidate after local health checks pass.";
    };

    allowedFlakePaths = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = ["/etc/nixos"];
      description = "Whitelist of flake paths that homelab-deployd may deploy from.";
    };

    healthProfiles = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = ["base"];
      description = "Default health-check profiles for deployments.";
    };

    verifyAttempts = lib.mkOption {
      type = lib.types.int;
      default = 6;
      description = "Number of local health-check verification attempts after switch.";
    };

    verifyPollIntervalSeconds = lib.mkOption {
      type = lib.types.int;
      default = 10;
      description = "Delay between local health-check verification attempts.";
    };

    switchMode = lib.mkOption {
      type = lib.types.enum ["switch" "test"];
      default = "switch";
      description = "Activation mode used by deployd when applying the candidate generation.";
    };

    ingressPorts = lib.mkOption {
      type = lib.types.nullOr (lib.types.listOf lib.types.port);
      default = null;
      description = "Override expected ingress listen ports for the deployd ingress health profile.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      self.packages.${pkgs.system}.deployd
      self.packages.${pkgs.system}.healthcheck
      self.packages.${pkgs.system}.rollback-helper
    ];

    environment.etc."homelab-deployd/config.json".text = configJson;

    systemd.tmpfiles.rules = [
      "d ${cfg.stateDir} 0700 root root - -"
      "d ${cfg.stateDir}/deployments 0700 root root - -"
      "d ${cfg.stateDir}/logs 0700 root root - -"
      "d ${cfg.stateDir}/rollback 0700 root root - -"
      "f ${cfg.stateDir}/state.json 0600 root root - -"
      "r ${cfg.socketPath}"
    ];

    systemd.services.homelab-deployd-reconcile = {
      description = "homelab deployd state reconciliation";
      before = ["homelab-deployd.service"];
      wantedBy = ["multi-user.target"];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${deploydBin} --config /etc/homelab-deployd/config.json reconcile";
      };
    };

    systemd.services.homelab-deployd = {
      description = "homelab deployd local socket API";
      wantedBy = ["multi-user.target"];
      after = ["network-online.target" "homelab-deployd-reconcile.service"];
      wants = ["network-online.target"];
      serviceConfig = {
        Type = "simple";
        ExecStart = "${deploydBin} --config /etc/homelab-deployd/config.json serve --socket-path ${cfg.socketPath}";
        Restart = "always";
        RestartSec = "3s";
      };
    };
  };
}
