{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.homelab.core.services.homeAssistant;
  router = config.homelab.core.network.router;
  lanIp = lib.head (lib.splitString "/" router.lanAddress);
  mqttHostDefault =
    if (config.homelab.core.services.mqtt.enable or false) && (config.homelab.core.services.mqtt.bindToLan or false)
    then
      if config.homelab.core.network.netns.enable or false
      then config.homelab.core.network.netns.ip
      else lanIp
    else "127.0.0.1";
  apiHostDefault =
    if config.homelab.core.network.netns.enable or false
    then config.homelab.core.network.netns.ip
    else "127.0.0.1";
  apiUrlDefault = "http://${apiHostDefault}:${toString cfg.port}";
  haApiScript = name: text:
    pkgs.writeShellApplication {
      inherit name text;
      runtimeInputs = [
        pkgs.curl
        pkgs.jq
      ];
    };
  tokenFile =
    if config.homelab.core.secrets.materialization.homeAssistant.enable or false
    then toString config.homelab.core.secrets.materialization.homeAssistant.tokenFile
    else "/run/secrets/home_assistant_long_lived_token";
  authHeader = ''
    : "''${HASS_SERVER:=${apiUrlDefault}}"
    if [ -z "''${HASS_TOKEN:-}" ] && [ -r ${lib.escapeShellArg tokenFile} ]; then
      HASS_TOKEN="$(tr -d '\n' < ${lib.escapeShellArg tokenFile})"
    fi
    if [ -z "''${HASS_TOKEN:-}" ]; then
      echo "HASS_TOKEN is required. Create one in Home Assistant: Profile -> Security -> Long-lived access tokens" >&2
      echo "Then run: export HASS_TOKEN=<token>" >&2
      exit 2
    fi
  '';
in {
  options.homelab.home-assistant = {
    enable = lib.mkEnableOption "Home Assistant on the N150 homelab box";

    port = lib.mkOption {
      type = lib.types.port;
      default = 8123;
      description = "TCP port for the Home Assistant web UI.";
    };

    usePostgres = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Use PostgreSQL for the Home Assistant recorder database.";
    };

    postgresDb = lib.mkOption {
      type = lib.types.str;
      default = "hass";
      description = "PostgreSQL database name to use for Home Assistant.";
    };

    postgresUser = lib.mkOption {
      type = lib.types.str;
      default = "hass";
      description = "PostgreSQL role name to use for Home Assistant.";
    };

    useXForwardedFor = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable use_x_forwarded_for for reverse-proxy deployments.";
    };

    trustedProxies = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = ["127.0.0.1"];
      description = ''
        List of trusted reverse proxies for Home Assistant (IP or CIDR).
        Required when use_x_forwarded_for is enabled.
      '';
      example = [
        "127.0.0.1"
        "10.27.0.1"
        "10.80.0.0/24"
      ];
    };

    mqtt = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = config.homelab.core.services.mqtt.enable or false;
        description = "Enable Home Assistant's MQTT integration.";
      };

      host = lib.mkOption {
        type = lib.types.str;
        default = mqttHostDefault;
        description = "MQTT broker host/IP for Home Assistant to connect to.";
      };

      port = lib.mkOption {
        type = lib.types.port;
        default = config.homelab.core.services.mqtt.port or 1883;
        description = "MQTT broker port for Home Assistant to connect to.";
      };

      tasmotaDiscovery = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable Home Assistant's Tasmota integration/discovery over MQTT.";
      };
    };

    publish = {
      enable = lib.mkEnableOption "publish Home Assistant through homelab.services";

      host = lib.mkOption {
        type = lib.types.str;
        default = "home-assistant.${router.domain}";
        description = "Hostname to register in homelab.services.";
      };

      access = lib.mkOption {
        type = lib.types.enum ["lan" "lan+vpn" "public"];
        default = "lan+vpn";
        description = "Access policy for the published Home Assistant service.";
      };
    };
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.publish.enable {
      homelab.services.enable = lib.mkDefault true;
      homelab.services.services.${cfg.publish.host} = {
        access = cfg.publish.access;
        upstream = apiUrlDefault;
        websockets = true;
      };
    })

    (lib.mkIf cfg.enable {
      homelab.backups.items.home-assistant = {
        label = "home-assistant state";
        paths = ["/var/lib/hass"];
        services = ["home-assistant.service"];
        requiredSecrets = [tokenFile];
        recoveryNotes = [
          "Restore /var/lib/hass before starting Home Assistant so automations, integrations, and local state come back cleanly."
          "If recorder uses PostgreSQL, also restore the PostgreSQL logical dump captured by homelab.backups.postgresql."
        ];
      };

      environment.systemPackages = [
        (haApiScript "ha-entities" ''
          ${authHeader}
          curl -fsS \
            -H "Authorization: Bearer $HASS_TOKEN" \
            -H "Content-Type: application/json" \
            "$HASS_SERVER/api/states" \
            | jq -r '.[] | [.entity_id, .state] | @tsv'
        '')
        (haApiScript "ha-state" ''
          ${authHeader}
          if [ "$#" -ne 1 ]; then
            echo "Usage: ha-state <entity_id>" >&2
            exit 2
          fi
          curl -fsS \
            -H "Authorization: Bearer $HASS_TOKEN" \
            -H "Content-Type: application/json" \
            "$HASS_SERVER/api/states/$1" \
            | jq .
        '')
        (haApiScript "ha-call" ''
          ${authHeader}
          if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
            echo "Usage: ha-call <domain.service> [json-payload]" >&2
            echo "Example: ha-call switch.turn_on '{\"entity_id\":\"switch.kitchen_bulb\"}'" >&2
            exit 2
          fi
          domain="''${1%%.*}"
          service="''${1#*.}"
          if [ "$domain" = "$service" ]; then
            echo "Service must be in domain.service form, e.g. switch.turn_on" >&2
            exit 2
          fi
          payload="''${2:-{}}"
          curl -fsS -X POST \
            -H "Authorization: Bearer $HASS_TOKEN" \
            -H "Content-Type: application/json" \
            -d "$payload" \
            "$HASS_SERVER/api/services/$domain/$service" \
            | jq .
        '')
      ];

      services.home-assistant = {
        enable = true;
        openFirewall = false;
        extraComponents =
          ["default_config" "mobile_app" "met" "esphome" "google_translate"]
          ++ lib.optionals cfg.mqtt.enable (["mqtt"] ++ lib.optional cfg.mqtt.tasmotaDiscovery "tasmota");
        extraPackages = lib.mkIf cfg.usePostgres (ps: with ps; [psycopg2]);
        config = {
          http = {
            server_host = "0.0.0.0";
            server_port = cfg.port;
            use_x_forwarded_for = cfg.useXForwardedFor;
            trusted_proxies = lib.mkIf (cfg.useXForwardedFor && cfg.trustedProxies != []) cfg.trustedProxies;
          };
          # Required by the Home Assistant Companion app.
          # Installing the component via extraComponents is not enough; HA also
          # needs the integration enabled in configuration.yaml.
          mobile_app = {};
          recorder = lib.mkIf cfg.usePostgres {
            db_url = "postgresql://${cfg.postgresUser}@/${cfg.postgresDb}";
          };
        };
      };
    })
  ];
}
