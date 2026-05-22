{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.homelab.core.controlPlane;
  extensionSourcesRegistry = builtins.fromJSON (builtins.readFile ../extensions/sources.json);
  approvedExtensionSources = lib.listToAttrs (map (source: {
      name = source.id;
      value = {
        url = source.url;
        metadataPath = source.metadataPath;
        approvedRevisions = map (entry: entry.rev) (source.approvedRevisions or []);
      };
    }) (extensionSourcesRegistry.sources or []));
  packDir = ../extensions/packs;
  packNames = builtins.attrNames (builtins.readDir packDir);
  packMetadataList = lib.filter (item: item != null) (map (name: let
      metadataFile = packDir + "/${name}/metadata.json";
    in
      if builtins.pathExists metadataFile
      then builtins.fromJSON (builtins.readFile metadataFile)
      else null)
    packNames);
  approvedExtensionPacks = lib.listToAttrs (map (meta: {
      name = meta.packId;
      value = {
        packVersion = meta.packVersion or null;
        lane = meta.lane or null;
        logicalSecrets = meta.logicalSecrets or [];
        publicationDefaults = meta.publicationDefaults or {};
        approvedSourceIds = map (source: source.id) (lib.filter (source:
          source.id == "${meta.packId}-pack" || source.metadataPath == "extensions/packs/${meta.packId}/metadata.json"
        ) (extensionSourcesRegistry.sources or []));
      };
    }) packMetadataList);

  servicesPayload = let
    svcEntries = lib.attrValues (config.homelab.core.publish.services or {});
    appEntries = lib.attrValues (config.homelab.core.publish.apps or {});
    toRow = kind: s: {
      inherit kind;
      host = s.host;
      access = s.access;
      upstream = s.upstream;
      websockets = s.websockets or false;
    };
  in
    map (toRow "service") svcEntries ++ map (toRow "app") appEntries;

  dnsRecordsPayload = map (r: {
    name = r.name;
    address = r.address;
  }) (config.homelab.core.network.router.dns.aRecords or []);

  runtimeConfig = builtins.toJSON {
    bindAddress = cfg.bindAddress;
    port = cfg.port;
    hostname = config.networking.hostName;
    domain = config.homelab.core.network.router.domain or null;
    leasesFile = cfg.leasesFile;
    deploydEnabled = config.homelab.deployd.enable or false;
    deploydBin = "/run/current-system/sw/bin/homelab-deployd";
    journalctlBin = "${pkgs.systemd}/bin/journalctl";
    systemctlBin = "${pkgs.systemd}/bin/systemctl";
    nixBin = "${pkgs.nix}/bin/nix";
    userManagedFile = cfg.userManagedFile;
    managedUsers = ["root" "tanmay"];
    defaultFlake = cfg.defaultFlake;
    confirmationTimeout = config.homelab.core.deployd.confirmationTimeout or "10m";
    healthProfiles = config.homelab.core.deployd.healthProfiles or [];
    fulfillSecretScript = cfg.fulfillSecretScript;
    aiSecretsDirectory = cfg.aiSecretsDirectory;
    services = servicesPayload;
    dnsRecords = dnsRecordsPayload;
    pendingSecrets = config.homelab.core.secrets.pending or [];
    secretInventory = config.homelab.core.secrets.inventory or {};
    allowedLogUnits = cfg.allowedLogUnits;
    serviceLogs = cfg.serviceLogs;
    extensionRequestStoreFile = cfg.extensionRequestStoreFile;
    extensionRequestTargetHosts = cfg.extensionRequestTargetHosts;
    extensionApprovalTtlSeconds = cfg.extensionApprovalTtlSeconds;
    genericWebFlakeAppSettingsSchema = "${../schemas/extensions/generic-web-flake-app-settings-v1alpha1.schema.json}";
    approvedExtensionSources = approvedExtensionSources;
    approvedExtensionPacks = approvedExtensionPacks;
  };

  controlPlanePython = pkgs.python3.withPackages (ps: [ps.jsonschema]);
  controlPlaneBin = pkgs.writeShellScriptBin "homelab-control-plane" ''
    exec ${controlPlanePython}/bin/python3 ${./control-plane.py} --config /etc/homelab-control-plane/config.json
  '';
in {
  options.homelab.controlPlane = {
    enable = lib.mkEnableOption "core homelab control plane API/dashboard service";

    publish = {
      enable = lib.mkEnableOption "publish the control plane through homelab.core.publish";

      host = lib.mkOption {
        type = lib.types.str;
        default = "homelab.${config.homelab.core.network.router.domain}";
        description = "Hostname to register for the control plane.";
      };

      access = lib.mkOption {
        type = lib.types.enum ["lan" "lan+vpn" "public"];
        default = "lan+vpn";
        description = "Access policy for the published control plane.";
      };
    };

    bindAddress = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Listen address for the control plane API.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 9080;
      description = "Listen port for the control plane API.";
    };

    defaultFlake = lib.mkOption {
      type = lib.types.str;
      default = "/etc/nixos";
      description = "Default flake path used by deploy requests triggered via the control plane.";
    };

    userManagedFile = lib.mkOption {
      type = lib.types.str;
      default = "/etc/nixos/homelab/user-managed.nix";
      description = "Writable declarative user-managed config file edited by the dashboard.";
    };

    leasesFile = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/dnsmasq/dnsmasq.leases";
      description = "dnsmasq leases file to expose via the API.";
    };

    fulfillSecretScript = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "${cfg.defaultFlake}/scripts/fulfill-ai-secret.sh";
      description = "Trusted helper used by the control plane to fulfill requested secrets without returning plaintext.";
    };

    aiSecretsDirectory = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "${cfg.defaultFlake}/secrets/trusted/ai";
      description = "Mutable AI secret directory used to re-check fulfilled secret file existence at runtime.";
    };

    allowedLogUnits = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "homelab-deployd.service"
        "nginx.service"
        "dnsmasq.service"
        "home-assistant.service"
        "mosquitto.service"
        "ttyd.service"
        "ha-status-page.service"
        "pi-remote-web-ui.service"
      ];
      description = "Systemd units whose logs may be queried through the control plane API.";
    };

    serviceLogs = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule ({ ... }: {
        options = {
          kind = lib.mkOption {
            type = lib.types.enum ["service" "app"];
            description = "Published item kind for service-scoped log access.";
          };

          access = lib.mkOption {
            type = lib.types.enum ["lan" "lan+vpn" "public"];
            description = "Access class associated with the published host.";
          };

          unit = lib.mkOption {
            type = lib.types.str;
            description = "Approved systemd unit that backs this published host's logs.";
          };
        };
      }));
      default = {};
      description = "Allowlisted published hosts that may expose logs through the service-scoped control-plane logs API.";
    };

    extensionRequestStoreFile = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/homelab-control-plane/extension-requests.json";
      description = "Persistent JSON store for typed extension provisioning requests handled by the control plane.";
    };

    extensionRequestTargetHosts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [config.networking.hostName];
      description = "Allowlisted target hosts accepted by the control-plane extension request APIs.";
    };

    extensionApprovalTtlSeconds = lib.mkOption {
      type = lib.types.ints.positive;
      default = 900;
      description = "Maximum age in seconds for an extension request approval before a fresh approval is required for deploy.";
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      environment.systemPackages = [controlPlaneBin];
      environment.etc."homelab-control-plane/config.json".text = runtimeConfig;

      systemd.services.homelab-control-plane = {
        description = "Homelab control plane API";
        wantedBy = ["multi-user.target"];
        after = ["network-online.target" "homelab-deployd.service"];
        wants = ["network-online.target"];
        restartTriggers = [config.environment.etc."homelab-control-plane/config.json".source];
        serviceConfig = {
          Type = "simple";
          ExecStart = "${controlPlaneBin}/bin/homelab-control-plane";
          Restart = "always";
          RestartSec = "3s";
          User = "root";
          Group = "root";
        };
      };
    }

    (lib.mkIf cfg.publish.enable {
      homelab.services.enable = lib.mkDefault true;
      homelab.services.apps.${cfg.publish.host} = {
        access = cfg.publish.access;
        upstream = "http://${cfg.bindAddress}:${toString cfg.port}";
        websockets = false;
      };
    })
  ]);
}
