{
  config,
  lib,
  ...
}: let
  cfg = config.homelab.core.services.mqtt;
  router = config.homelab.core.network.router;
  lanIp = lib.head (lib.splitString "/" router.lanAddress);
  bindIp =
    if config.homelab.core.network.netns.enable or false
    then config.homelab.core.network.netns.ip
    else lanIp;
in {
  options.homelab.mqtt = {
    enable = lib.mkEnableOption "Mosquitto MQTT broker for homelab devices (e.g. Tasmota)";

    port = lib.mkOption {
      type = lib.types.port;
      default = 1883;
      description = "TCP port for the MQTT broker.";
    };

    bindToLan = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Bind the listener to the LAN IP (from homelab.router.lanAddress) instead of 0.0.0.0.";
    };

    allowAnonymous = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Allow unauthenticated connections.

        Prefer disabling this and configuring users/passwords via services.mosquitto.listeners.*.users
        (managed via secrets), but anonymous + LAN-only can be a reasonable starting point.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    homelab.backups.items.mosquitto = {
      label = "mosquitto broker state";
      paths = ["/var/lib/mosquitto"];
      services = ["mosquitto.service"];
      recoveryNotes = [
        "Restore /var/lib/mosquitto if you rely on persistent MQTT state or retained messages."
      ];
    };

    services.mosquitto = {
      enable = true;
      listeners = [
        {
          port = cfg.port;
          address =
            if cfg.bindToLan
            then bindIp
            else null;
          omitPasswordAuth = cfg.allowAnonymous;
          acl = lib.mkIf cfg.allowAnonymous ["topic readwrite #"];
          settings.allow_anonymous = cfg.allowAnonymous;
        }
      ];
    };

    homelab.firewall.extraLanTcpPorts = lib.mkIf config.homelab.core.network.firewall.enable (lib.mkAfter [cfg.port]);
  };
}
