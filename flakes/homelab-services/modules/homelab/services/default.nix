{
  config,
  lib,
  ...
}: let
  cfg = config.homelab.services;

  accessType = lib.types.enum [
    "lan"
    "lan+vpn"
    "public"
  ];
  hostOverrideOptions = {
    zone = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional declared DNS zone for validation/grouping.";
    };

    access = lib.mkOption {
      type = lib.types.nullOr accessType;
      default = null;
      description = "Optional per-host access override; inherits service access when unset.";
    };

    enableACME = lib.mkOption {
      type = lib.types.nullOr lib.types.bool;
      default = null;
      description = "Optional per-host ACME override; inherits service enableACME when unset.";
    };

    forceSSL = lib.mkOption {
      type = lib.types.nullOr lib.types.bool;
      default = null;
      description = "Optional per-host forceSSL override; inherits service forceSSL when unset.";
    };

    publishLanDns = lib.mkOption {
      type = lib.types.nullOr lib.types.bool;
      default = null;
      description = "Optional per-host LAN DNS publishing override; inherits service publishLanDns when unset.";
    };
  };
  hostOverrideModule = {
    options = hostOverrideOptions // {
      name = lib.mkOption {
        type = lib.types.str;
        description = "Concrete FQDN for this published host.";
      };
    };
  };
  hostAliasModule = {
    options = hostOverrideOptions // {
      subdomain = lib.mkOption {
        type = lib.types.str;
        description = "Subdomain label to combine with zone into a concrete host name.";
      };

      zone = lib.mkOption {
        type = lib.types.str;
        description = "DNS zone to combine with subdomain into a concrete host name.";
      };
    };
  };

  entryModule = {name, ...}: {
    options = {
      host = lib.mkOption {
        type = lib.types.str;
        default = name;
        description = "Service hostname (defaults to the attrset key when hosts/hostAliases are unset).";
      };

      access = lib.mkOption {
        type = accessType;
        default = "lan";
        description = ''
          Access policy for this service:

          - `lan`: reachable only from local/private networks.
          - `lan+vpn`: reachable from local/private networks and VPN clients.
          - `public`: reachable from the internet.

          Note: `lan` includes both `homelab.router.lanCidr` and `homelab.router.upstreamCidr`
          because both are treated as trusted local networks in this topology.
        '';
      };

      upstream = lib.mkOption {
        type = lib.types.str;
        example = "http://10.27.0.2:8123";
        description = "Upstream URL for the reverse proxy.";
      };

      websockets = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable WebSocket proxying for this vhost.";
      };

      enableACME = lib.mkOption {
        type = lib.types.bool;
        default = config.homelab.lanHttpsProxy.acme.enable or false;
        description = "Issue/renew a certificate for this vhost via ACME.";
      };

      forceSSL = lib.mkOption {
        type = lib.types.bool;
        default = config.homelab.lanHttpsProxy.acme.enable or false;
        description = "Redirect HTTP to HTTPS (requires ACME or manual cert configuration).";
      };

      enforceAccess = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Generate nginx allow/deny rules from `access`.";
      };

      extraAllowedCidrs = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Additional CIDRs to allow when `enforceAccess = true`.";
      };

      extraNginxConfig = lib.mkOption {
        type = lib.types.lines;
        default = "";
        description = "Extra nginx config appended after the generated access policy.";
      };

      publishLanDns = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Publish this hostname into LAN dnsmasq (via homelab.serviceRegistry).";
      };

      hosts = lib.mkOption {
        type = lib.types.listOf (lib.types.submodule hostOverrideModule);
        default = [];
        description = "Concrete host publications for this service/app. When set, the legacy attr-key-as-host publication is not generated.";
      };

      hostAliases = lib.mkOption {
        type = lib.types.listOf (lib.types.submodule hostAliasModule);
        default = [];
        description = "Convenience host aliases expressed as subdomain + zone; lowered into concrete host publications.";
      };
    };
  };

  servicesList = lib.attrValues cfg.services;
  appsList = lib.attrValues cfg.apps;
  rawEntriesList = servicesList ++ appsList;

  inheritOr = value: fallback:
    if value == null
    then fallback
    else value;
  mkConcrete = entry: hostSpec: {
    host = hostSpec.name;
    access = inheritOr hostSpec.access entry.access;
    upstream = entry.upstream;
    websockets = entry.websockets;
    enableACME = inheritOr hostSpec.enableACME entry.enableACME;
    forceSSL = inheritOr hostSpec.forceSSL entry.forceSSL;
    enforceAccess = entry.enforceAccess;
    extraAllowedCidrs = entry.extraAllowedCidrs;
    extraNginxConfig = entry.extraNginxConfig;
    publishLanDns = inheritOr hostSpec.publishLanDns entry.publishLanDns;
    declaredZone = hostSpec.zone;
  };
  mkAliasSpec = alias: {
    name = "${alias.subdomain}.${alias.zone}";
    zone = alias.zone;
    access = alias.access;
    enableACME = alias.enableACME;
    forceSSL = alias.forceSSL;
    publishLanDns = alias.publishLanDns;
  };
  concreteForEntry = entry: let
    hostSpecs =
      if entry.hosts != [] || entry.hostAliases != []
      then entry.hosts ++ (map mkAliasSpec entry.hostAliases)
      else [
        {
          name = entry.host;
          zone = null;
          access = null;
          enableACME = null;
          forceSSL = null;
          publishLanDns = null;
        }
      ];
  in
    map (hostSpec: mkConcrete entry hostSpec) hostSpecs;
  entriesList = lib.flatten (map concreteForEntry rawEntriesList);
  entryHosts = map (s: s.host) entriesList;
  duplicateHosts = builtins.filter (host: (builtins.length (builtins.filter (candidate: candidate == host) entryHosts)) > 1) (lib.unique entryHosts);
  zoneDeclarationMismatches = builtins.filter (s: s.declaredZone != null && !(s.host == s.declaredZone || lib.hasSuffix ".${s.declaredZone}" s.host)) entriesList;
  lanCidr = config.homelab.router.lanCidr or null;
  upstreamCidr = config.homelab.router.upstreamCidr or null;
  vpnCidr = config.homelab.firewall.vpnCidr or null;

  accessToExposure = access:
    if access == "lan"
    then "lan"
    else if access == "lan+vpn"
    then "vpn"
    else "public";

  accessAllowedCidrs = s:
    builtins.filter (cidr: cidr != null) (
      [
        lanCidr
        upstreamCidr
      ]
      ++ lib.optionals (s.access == "lan+vpn") [vpnCidr]
      ++ s.extraAllowedCidrs
    );

  accessAcl = s:
    if (!s.enforceAccess) || (s.access == "public")
    then ""
    else
      lib.concatLines (
        (map (cidr: "allow ${cidr};") (accessAllowedCidrs s))
        ++ ["deny all;"]
      );

  vhostExtraConfig = s:
    lib.concatStringsSep "\n" (builtins.filter (x: x != "") [
      (accessAcl s)
      s.extraNginxConfig
    ]);

  knownZoneNames = lib.attrNames (config.homelab.core.domains.zones or {});
  legacyZone = config.homelab.serviceRegistry.cloudflare.zone or null;
  candidateZoneNames = lib.unique (knownZoneNames ++ lib.optionals (legacyZone != null) [legacyZone]);
  sortedZoneNames = lib.sort (a: b: (builtins.stringLength a) > (builtins.stringLength b)) candidateZoneNames;
  hostInZone = host: zone: host == zone || lib.hasSuffix ".${zone}" host;
  zoneForHost = host: let
    matches = builtins.filter (zone: hostInZone host zone) sortedZoneNames;
  in
    if matches == [] then null else lib.head matches;
  publicHostsByZone = let
    publicEntries = builtins.filter (s: s.access == "public") entriesList;
    hostsForZone = zone: map (s: s.host) (builtins.filter (s: zoneForHost s.host == zone) publicEntries);
    nonEmptyZones = builtins.filter (zone: hostsForZone zone != []) candidateZoneNames;
  in
    lib.listToAttrs (map (zone: {
      name = zone;
      value = hostsForZone zone;
    }) nonEmptyZones);
in {
  options.homelab.services = {
    enable = lib.mkEnableOption "Single-entry service definitions (proxy + DNS + access policy)";

    integrations = {
      proxy.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Generate reverse-proxy vhosts via homelab.lanHttpsProxy.";
      };

      serviceRegistry.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Publish service metadata and LAN DNS via homelab.serviceRegistry.";
      };
    };

    services = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule entryModule);
      default = {};
      description = "Service definitions backed by existing services.* or packaged applications.";
    };

    apps = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule entryModule);
      default = {};
      description = "Custom app definitions backed by bespoke modules or one-off code.";
    };

    publicHosts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      description = "Derived list of public hostnames.";
    };

    lanHosts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      description = "Derived list of LAN-only hostnames.";
    };

    lanVpnHosts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      description = "Derived list of LAN+VPN hostnames.";
    };

    publicHostsByZone = lib.mkOption {
      type = lib.types.attrsOf (lib.types.listOf lib.types.str);
      readOnly = true;
      description = "Derived public hostnames grouped by known DNS zone.";
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      assertions = [
        {
          assertion = (!cfg.integrations.proxy.enable) || (builtins.all (s: (s.access == "public") || (accessAllowedCidrs s != [])) entriesList);
          message = "homelab.services: non-public entries need router CIDRs available so access ACLs can be generated.";
        }
        {
          assertion = (!cfg.integrations.proxy.enable) || (!(builtins.any (s: s.access == "lan+vpn") entriesList)) || (vpnCidr != null);
          message = "homelab.services: at least one entry uses access = \"lan+vpn\", but homelab.firewall.vpnCidr is not set.";
        }
        {
          assertion = duplicateHosts == [];
          message = "homelab.services: duplicate concrete host publications are not allowed: ${lib.concatStringsSep ", " duplicateHosts}";
        }
        {
          assertion = zoneDeclarationMismatches == [];
          message = "homelab.services: concrete host publications must be inside their declared zone: ${lib.concatStringsSep ", " (map (s: "${s.host} (zone ${s.declaredZone})") zoneDeclarationMismatches)}";
        }
      ];

      homelab.services.publicHosts = map (s: s.host) (builtins.filter (s: s.access == "public") entriesList);
      homelab.services.lanHosts = map (s: s.host) (builtins.filter (s: s.access == "lan") entriesList);
      homelab.services.lanVpnHosts = map (s: s.host) (builtins.filter (s: s.access == "lan+vpn") entriesList);
      homelab.services.publicHostsByZone = publicHostsByZone;
    }

    (lib.mkIf cfg.integrations.proxy.enable {
      homelab.lanHttpsProxy.enable = lib.mkDefault true;
      homelab.lanHttpsProxy.publishDns.enable = lib.mkDefault false;

      homelab.lanHttpsProxy.vhosts = lib.listToAttrs (
        map (s: {
          name = s.host;
          value = {
            host = s.host;
            upstream = s.upstream;
            websockets = s.websockets;
            enableACME = s.enableACME;
            forceSSL = s.forceSSL;
            publishDns = false;
            extraNginxConfig = vhostExtraConfig s;
          };
        })
        entriesList
      );
    })

    (lib.mkIf cfg.integrations.serviceRegistry.enable {
      homelab.serviceRegistry.enable = lib.mkDefault true;
      homelab.serviceRegistry.services = lib.listToAttrs (
        map (s: {
          name = s.host;
          value = {
            host = s.host;
            exposure = accessToExposure s.access;
            dns.lan.enable = s.publishLanDns;
          };
        })
        entriesList
      );
    })
  ]);
}
