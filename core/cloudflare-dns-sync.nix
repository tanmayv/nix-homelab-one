{config, lib, pkgs, ...}: let
  cfg = config.homelab.core.domains.cloudflareDnsSync;
  zones = config.homelab.core.domains.zones or {};
  publicHostsByZone = config.homelab.core.publish.publicHostsByZone or {};

  sanitizeZone = zone: lib.replaceStrings ["."] ["-"] zone;

  zoneRecords = zoneName: zoneCfg: let
    serviceRecords = map (host: {
      name = host;
      type = "A";
      content = zoneCfg.publicDnsAddress;
      ttl = cfg.ttl;
      proxied = zoneCfg.publicProxied;
    }) (publicHostsByZone.${zoneName} or []);
    vpsRecords = lib.optionals zoneCfg.vpsRecord.enable [
      {
        name = zoneCfg.vpsRecord.name;
        type = "A";
        content = zoneCfg.publicDnsAddress;
        ttl = cfg.ttl;
        proxied = zoneCfg.vpsRecord.proxied;
      }
    ];
  in
    serviceRecords ++ vpsRecords;

  recordsByZone = lib.filterAttrs (_zone: records: records != []) (
    lib.mapAttrs zoneRecords zones
  );

  enabledCloudflareZones = lib.filterAttrs (zoneName: zoneCfg:
    cfg.enable
    && zoneCfg.provider == "cloudflare"
    && (recordsByZone.${zoneName} or []) != []) zones;

  unitNameFor = zoneName: "cloudflare-dns-sync-${sanitizeZone zoneName}";

  mkService = zoneName: zoneCfg: let
    recordsJson = builtins.toJSON (recordsByZone.${zoneName} or []);
  in {
    description = "Sync Cloudflare DNS A records for ${zoneName}";
    wants = ["network-online.target"];
    after = ["network-online.target"];
    wantedBy = ["multi-user.target"];

    serviceConfig = {
      Type = "oneshot";
      EnvironmentFile = zoneCfg.credentialsFile;
      WorkingDirectory = "/tmp";
    };

    path = [
      pkgs.curl
      pkgs.jq
      pkgs.coreutils
    ];

    script = ''
      set -euo pipefail

      if [ -z "''${CLOUDFLARE_DNS_API_TOKEN:-}" ]; then
        echo "CLOUDFLARE_DNS_API_TOKEN is not set (check environmentFile for ${zoneName})" >&2
        exit 1
      fi

      api="https://api.cloudflare.com/client/v4"
      zone_name=${lib.escapeShellArg zoneName}

      zone_id="$(
        curl -fsS \
          -H "Authorization: Bearer $CLOUDFLARE_DNS_API_TOKEN" \
          -H "Content-Type: application/json" \
          "$api/zones?name=$zone_name&status=active" \
        | jq -r '.result[0].id // empty'
      )"

      if [ -z "$zone_id" ]; then
        echo "Could not find active Cloudflare zone id for: $zone_name" >&2
        exit 1
      fi

      records=${lib.escapeShellArg recordsJson}

      echo "$records" | jq -c '.[]' | while read -r rec; do
        name="$(echo "$rec" | jq -r '.name')"
        type="$(echo "$rec" | jq -r '.type')"
        content="$(echo "$rec" | jq -r '.content')"
        ttl="$(echo "$rec" | jq -r '.ttl')"
        proxied="$(echo "$rec" | jq -r '.proxied')"

        existing_id="$(
          curl -fsS \
            -H "Authorization: Bearer $CLOUDFLARE_DNS_API_TOKEN" \
            -H "Content-Type: application/json" \
            "$api/zones/$zone_id/dns_records?type=$type&name=$name" \
          | jq -r '.result[0].id // empty'
        )"

        payload="$(jq -n \
          --arg type "$type" \
          --arg name "$name" \
          --arg content "$content" \
          --argjson ttl "$ttl" \
          --argjson proxied "$proxied" \
          '{type:$type,name:$name,content:$content,ttl:$ttl,proxied:$proxied}'
        )"

        if [ -n "$existing_id" ]; then
          curl -fsS -X PUT \
            -H "Authorization: Bearer $CLOUDFLARE_DNS_API_TOKEN" \
            -H "Content-Type: application/json" \
            --data "$payload" \
            "$api/zones/$zone_id/dns_records/$existing_id" \
            >/dev/null
          echo "Updated: $name ($type) -> $content"
        else
          curl -fsS -X POST \
            -H "Authorization: Bearer $CLOUDFLARE_DNS_API_TOKEN" \
            -H "Content-Type: application/json" \
            --data "$payload" \
            "$api/zones/$zone_id/dns_records" \
            >/dev/null
          echo "Created: $name ($type) -> $content"
        fi
      done
    '';
  };

  mkTimer = zoneName: _zoneCfg: {
    description = "Periodic Cloudflare DNS sync for ${zoneName}";
    wantedBy = ["timers.target"];
    timerConfig = {
      OnBootSec = "2m";
      OnUnitActiveSec = cfg.interval;
      RandomizedDelaySec = "3m";
      Persistent = true;
    };
  };

  allRecordZones = lib.attrNames recordsByZone;
  recordZonesMissingCredentials = builtins.filter (zoneName: (zones.${zoneName}.credentialsFile or null) == null) allRecordZones;
  recordZonesMissingAddress = builtins.filter (zoneName: (zones.${zoneName}.publicDnsAddress or null) == null) allRecordZones;
  recordOutsideZone = record: zoneName: !(record.name == zoneName || lib.hasSuffix ".${zoneName}" record.name);
  badZoneRecords = lib.flatten (map (zoneName:
    map (record: "${record.name} (zone ${zoneName})") (builtins.filter (record: recordOutsideZone record zoneName) (recordsByZone.${zoneName} or []))
  ) allRecordZones);
in {
  options.homelab.core.domains.cloudflareDnsSync = {
    enable = lib.mkEnableOption "generated per-zone Cloudflare DNS sync units";

    autoSync = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable periodic timers for generated per-zone Cloudflare DNS sync units.";
    };

    interval = lib.mkOption {
      type = lib.types.str;
      default = "30m";
      description = "systemd OnUnitActiveSec interval for per-zone Cloudflare DNS sync timers.";
    };

    ttl = lib.mkOption {
      type = lib.types.int;
      default = 300;
      description = "TTL in seconds for generated Cloudflare DNS A records.";
    };

    recordsByZone = lib.mkOption {
      type = lib.types.attrsOf (lib.types.listOf lib.types.attrs);
      readOnly = true;
      description = "Derived Cloudflare DNS A records grouped by zone.";
    };

    unitNames = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      readOnly = true;
      description = "Derived systemd service names for zones with generated records.";
    };
  };

  config = lib.mkMerge [
    {
      homelab.core.domains.cloudflareDnsSync.recordsByZone = recordsByZone;
      homelab.core.domains.cloudflareDnsSync.unitNames = lib.mapAttrs (zoneName: _records: unitNameFor zoneName) recordsByZone;
    }

    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = recordZonesMissingCredentials == [];
          message = "Cloudflare DNS sync enabled but these zones lack credentialsFile: ${lib.concatStringsSep ", " recordZonesMissingCredentials}";
        }
        {
          assertion = recordZonesMissingAddress == [];
          message = "Cloudflare DNS sync enabled but these zones lack publicDnsAddress: ${lib.concatStringsSep ", " recordZonesMissingAddress}";
        }
        {
          assertion = badZoneRecords == [];
          message = "Cloudflare DNS sync records must be inside their declared zone: ${lib.concatStringsSep ", " badZoneRecords}";
        }
      ];

      systemd.services = lib.mapAttrs' (zoneName: zoneCfg: {
        name = unitNameFor zoneName;
        value = mkService zoneName zoneCfg;
      }) enabledCloudflareZones;

      systemd.timers = lib.mkIf cfg.autoSync (lib.mapAttrs' (zoneName: zoneCfg: {
        name = unitNameFor zoneName;
        value = mkTimer zoneName zoneCfg;
      }) enabledCloudflareZones);
    })
  ];
}
