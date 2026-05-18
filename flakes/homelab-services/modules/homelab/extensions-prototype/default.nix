{
  config,
  lib,
  options,
  ...
}: let
  # Experimental/test-only prototype lowerer. It is safe to import into production
  # host configs while disabled, but runtime enablement should remain canary-only
  # until authoritative registry/instance/pack validation and runtime hardening are wired.
  cfg = config.homelab.extensionsPrototype;
  ir = if cfg.enable && cfg.irFile != null then builtins.fromJSON (builtins.readFile cfg.irFile) else null;
  hasBackupsOption = lib.hasAttrByPath ["homelab" "backups" "items"] options;
  authoritativeMode = cfg.enable && cfg.instanceId != null;
  instanceFile =
    if authoritativeMode
    then "${cfg.instancesDir}/${cfg.instanceId}.json"
    else null;
  instance =
    if authoritativeMode
    then builtins.fromJSON (builtins.readFile instanceFile)
    else null;
  registry =
    if authoritativeMode
    then builtins.fromJSON (builtins.readFile cfg.registryFile)
    else null;
  pack =
    if authoritativeMode
    then builtins.fromJSON (builtins.readFile cfg.packMetadataFile)
    else null;
  source =
    if authoritativeMode
    then lib.findFirst (item: item.id == instance.sourceId) null registry.sources
    else null;
  approvedRevisions =
    if source == null
    then []
    else map (item: item.rev) source.approvedRevisions;
  safeIdentifierPattern = "^[a-z0-9]+([._-][a-z0-9]+)*$";
  isSafeIdentifier = value: builtins.isString value && (builtins.match safeIdentifierPattern value != null);
  findService = name: lib.findFirst (service: service.name == name) null ir.services;
  findPort = service: portName: lib.findFirst (port: port.name == portName) null (service.ports or []);
  findPackLogicalSecret = logicalName:
    if authoritativeMode
    then lib.findFirst (item: item.name == logicalName) null (pack.logicalSecrets or [])
    else null;
  resolveSecretName = ref:
    if authoritativeMode && builtins.hasAttr ref.logicalName (instance.logicalSecrets or {})
    then instance.logicalSecrets.${ref.logicalName}
    else ref.secretId;
  mkSecretRuntimePath = ref: "/run/secrets/${resolveSecretName ref}";
  mkSystemdServiceName = serviceName: "extension-${ir.instanceId}-${serviceName}.service";
  mkStateDirectoryName = service: dir: "extension-${ir.instanceId}-${service.name}-${dir.logicalName}";

  secretRefBindings =
    lib.concatMap (
      service:
        map (ref: {
          inherit ref;
          serviceName = service.name;
        }) (service.secretRefs or [])
    )
    ir.services;
  instanceLogicalSecretNames =
    if authoritativeMode
    then builtins.attrNames (instance.logicalSecrets or {})
    else [];
  resolvedSecretNames = map (binding: resolveSecretName binding.ref) secretRefBindings;
  packLogicalSecretNames =
    if authoritativeMode
    then map (item: item.name) (pack.logicalSecrets or [])
    else [];

  mkService = service: {
    name = "extension-${ir.instanceId}-${service.name}";
    value = {
      description = "Extension ${ir.instanceId} service ${service.name}";
      wantedBy = ["multi-user.target"];
      unitConfig = lib.optionalAttrs ((service.secretRefs or []) != []) {
        ConditionPathExists = map mkSecretRuntimePath (service.secretRefs or []);
      };
      serviceConfig = {
        ExecStart = lib.escapeShellArgs service.runtime.command;
        DynamicUser = true;
        Restart = "always";
        RestartSec = "5s";
        StateDirectory = map (dir: mkStateDirectoryName service dir) (service.stateDirs or []);
        LoadCredential = map (ref: "${ref.logicalName}:${mkSecretRuntimePath ref}") (service.secretRefs or []);
      };
    };
  };

  mkPublishedApp = publish: let
    service = findService publish.service;
    port =
      if service == null
      then null
      else findPort service publish.portName;
  in {
    name = publish.host;
    value = {
      host = publish.host;
      access = "lan";
      upstream = "http://127.0.0.1:${toString port.containerPort}";
      websockets = false;
    };
  };

  mkLoweredHealthCheck = check: let
    service = findService check.service;
    port =
      if check ? portName && service != null
      then findPort service check.portName
      else null;
  in {
    type = check.type;
    service = check.service;
    unit = mkSystemdServiceName check.service;
    portName = check.portName or null;
    path = check.path or null;
    expect = check.expect or null;
    url =
      if check.type == "http"
      then "http://127.0.0.1:${toString port.containerPort}${check.path or "/"}"
      else null;
    port =
      if port == null
      then null
      else port.containerPort;
  };

  mkBackupItem = item: let
    stateDirectoryName = mkStateDirectoryName (findService item.service) {logicalName = item.stateDir;};
  in {
    name = "extension-${ir.instanceId}-${item.service}-${item.stateDir}";
    value = {
      label = "extension ${ir.instanceId} ${item.service} ${item.stateDir}";
      paths = ["/var/lib/${stateDirectoryName}"];
      services = [(mkSystemdServiceName item.service)];
      recoveryNotes = [item.recoveryNote];
    };
  };

  extensionSecretRequests =
    lib.foldl' (
      acc: binding: let
        requestName = resolveSecretName binding.ref;
        packSecret = findPackLogicalSecret binding.ref.logicalName;
        existing =
          acc.${
            requestName
          } or {
            app = "extension-${ir.instanceId}";
            key = requestName;
            owner = "root";
            group = "root";
            mode = "0400";
            path = "/run/secrets/${requestName}";
            restartUnits = [];
            reloadUnits = [];
            description = null;
            requestedBy = ir.instanceId;
          };
      in
        acc
        // {
          ${requestName} =
            existing
            // {
              restartUnits = lib.unique (existing.restartUnits ++ [(mkSystemdServiceName binding.serviceName)]);
              description =
                if existing.description != null
                then existing.description
                else if packSecret == null
                then null
                else packSecret.description or null;
              requestedBy = ir.instanceId;
            };
        }
    ) {}
    secretRefBindings;

  extensionSecretRequestsForOptions =
    lib.mapAttrs (
      _: req: {
        app = lib.mkDefault req.app;
        key = lib.mkDefault req.key;
        owner = lib.mkDefault req.owner;
        group = lib.mkDefault req.group;
        mode = lib.mkDefault req.mode;
        path = lib.mkDefault req.path;
        restartUnits = lib.mkAfter req.restartUnits;
        reloadUnits = lib.mkDefault req.reloadUnits;
        description = lib.mkDefault req.description;
        requestedBy = lib.mkDefault req.requestedBy;
      }
    ) extensionSecretRequests;
in {
  options.homelab.extensionsPrototype = {
    enable = lib.mkEnableOption "experimental/test-only prototype generic-app lowering from Extension IR";

    irFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "JSON file containing one Extension IR document.";
    };

    instanceId = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional authoritative instance id to validate against registry/instance/pack metadata before lowering.";
    };

    registryFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Optional authoritative source registry file used in prototype validation.";
    };

    instancesDir = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Optional authoritative instances directory used in prototype validation.";
    };

    packMetadataFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Optional pack metadata file used in prototype validation.";
    };

    loweredHealthChecks = lib.mkOption {
      type = lib.types.listOf lib.types.anything;
      readOnly = true;
      description = "Derived prototype health-check metadata lowered from Extension IR for testing and future integration.";
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      assertions = [
        {
          assertion = cfg.irFile != null;
          message = "homelab.extensionsPrototype.enable requires irFile to be set.";
        }
        {
          assertion = ir.apiVersion == "extension-ir/v1alpha1" && ir.kind == "ExtensionIR";
          message = "homelab.extensionsPrototype requires an Extension IR v1alpha1 document.";
        }
        {
          assertion = builtins.all (service: service.runtime.type == "package-command" && service.runtime ? command) ir.services;
          message = "homelab.extensionsPrototype currently supports only package-command services with runtime.command.";
        }
        {
          assertion = (!authoritativeMode) || (cfg.registryFile != null && cfg.instancesDir != null && cfg.packMetadataFile != null);
          message = "homelab.extensionsPrototype authoritative mode requires registryFile, instancesDir, and packMetadataFile.";
        }
        {
          assertion = (!authoritativeMode) || builtins.pathExists instanceFile;
          message = "homelab.extensionsPrototype authoritative mode requires an instance file at instancesDir/<instanceId>.json.";
        }
        {
          assertion = (!authoritativeMode) || (source != null && builtins.elem instance.revision approvedRevisions && instance.packId == pack.packId && pack.renderApiVersion == ir.apiVersion && instance.instanceId == ir.instanceId);
          message = "homelab.extensionsPrototype authoritative mode requires registry approval, matching pack metadata, and matching instance/IR identity.";
        }
        {
          assertion = (!authoritativeMode) || instance.enabled;
          message = "homelab.extensionsPrototype authoritative mode requires the selected instance to have enabled = true.";
        }
        {
          assertion = (!authoritativeMode) || builtins.all (binding: builtins.hasAttr binding.ref.logicalName (instance.logicalSecrets or {})) secretRefBindings;
          message = "homelab.extensionsPrototype secretRefs must map to instance.logicalSecrets in authoritative mode.";
        }
        {
          assertion = (!authoritativeMode) || ((pack.logicalSecrets or []) == []) || builtins.all (binding: (findPackLogicalSecret binding.ref.logicalName) != null) secretRefBindings;
          message = "homelab.extensionsPrototype secretRefs must be declared by pack logicalSecrets in authoritative mode.";
        }
        {
          assertion = builtins.all (binding: isSafeIdentifier binding.ref.logicalName) secretRefBindings;
          message = "homelab.extensionsPrototype secretRefs.logicalName values must use safe credential identifiers (lowercase letters/digits with optional ., _, - separators).";
        }
        {
          assertion = builtins.all isSafeIdentifier resolvedSecretNames;
          message = "homelab.extensionsPrototype resolved secret names must use safe /run/secrets path identifiers (lowercase letters/digits with optional ., _, - separators).";
        }
        {
          assertion = (!authoritativeMode) || (builtins.all isSafeIdentifier instanceLogicalSecretNames && builtins.all isSafeIdentifier (builtins.attrValues (instance.logicalSecrets or {})) && builtins.all isSafeIdentifier packLogicalSecretNames);
          message = "homelab.extensionsPrototype authoritative logical secret names and bindings must use safe identifiers.";
        }
        {
          assertion = builtins.all (publish: publish.access == "lan") (ir.publishRequests or []);
          message = "homelab.extensionsPrototype publish lowering currently supports only access = \"lan\".";
        }
        {
          assertion = builtins.all (publish: let service = findService publish.service; in service != null && (findPort service publish.portName) != null) (ir.publishRequests or []);
          message = "homelab.extensionsPrototype publishRequests must reference an existing service and port.";
        }
        {
          assertion = builtins.all (check: let service = findService check.service; in service != null && ((! (check ? portName)) || (findPort service check.portName) != null)) (ir.healthChecks or []);
          message = "homelab.extensionsPrototype healthChecks must reference an existing service and port when portName is used.";
        }
        {
          assertion = builtins.all (item: let service = findService item.service; in service != null && builtins.any (dir: dir.logicalName == item.stateDir) (service.stateDirs or [])) (ir.backupItems or []);
          message = "homelab.extensionsPrototype backupItems must reference an existing service and stateDir.";
        }
      ];

      systemd.services = lib.listToAttrs (map mkService ir.services);
      homelab.extensionsPrototype.loweredHealthChecks = map mkLoweredHealthCheck (ir.healthChecks or []);
    }

    (lib.mkIf ((ir.publishRequests or []) != []) {
      homelab.services.enable = true;
      homelab.services.integrations.proxy.enable = false;
      homelab.services.integrations.serviceRegistry.enable = true;
      homelab.services.apps = lib.listToAttrs (map mkPublishedApp (ir.publishRequests or []));
    })

    (lib.mkIf (hasBackupsOption && ((ir.backupItems or []) != [])) {
      homelab.backups.items = lib.listToAttrs (map mkBackupItem (ir.backupItems or []));
    })

    (lib.mkIf (secretRefBindings != []) {
      homelab.aiSecrets.requests = extensionSecretRequestsForOptions;
    })
  ]);
}
