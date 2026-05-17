{
  config,
  lib,
  ...
}: let
  # Experimental/test-only prototype lowerer. Do not import into production host configs
  # until authoritative registry/instance/pack validation and runtime hardening are wired.
  cfg = config.homelab.extensionsPrototype;
  ir = builtins.fromJSON (builtins.readFile cfg.irFile);
  authoritativeMode = cfg.instanceId != null;
  instanceFile = if authoritativeMode then "${cfg.instancesDir}/${cfg.instanceId}.json" else null;
  instance = if authoritativeMode then builtins.fromJSON (builtins.readFile instanceFile) else null;
  registry = if authoritativeMode then builtins.fromJSON (builtins.readFile cfg.registryFile) else null;
  pack = if authoritativeMode then builtins.fromJSON (builtins.readFile cfg.packMetadataFile) else null;
  source = if authoritativeMode then lib.findFirst (item: item.id == instance.sourceId) null registry.sources else null;
  approvedRevisions = if source == null then [] else map (item: item.rev) source.approvedRevisions;
  mkStateDirectoryName = service: dir: "extension-${ir.instanceId}-${service.name}-${dir.logicalName}";
  mkService = service: {
    name = "extension-${ir.instanceId}-${service.name}";
    value = {
      description = "Extension ${ir.instanceId} service ${service.name}";
      wantedBy = ["multi-user.target"];
      serviceConfig = {
        ExecStart = lib.escapeShellArgs service.runtime.command;
        DynamicUser = true;
        Restart = "always";
        RestartSec = "5s";
        StateDirectory = map (dir: mkStateDirectoryName service dir) (service.stateDirs or []);
      };
    };
  };
in {
  options.homelab.extensionsPrototype = {
    enable = lib.mkEnableOption "experimental/test-only prototype generic-app lowering from Extension IR";

    irFile = lib.mkOption {
      type = lib.types.path;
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
  };

  config = lib.mkIf cfg.enable {
    assertions = [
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
    ];

    systemd.services = lib.listToAttrs (map mkService ir.services);
  };
}
