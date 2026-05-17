{
  config,
  lib,
  ...
}: let
  # Experimental/test-only prototype lowerer. Do not import into production host configs
  # until authoritative registry/instance/pack validation and runtime hardening are wired.
  cfg = config.homelab.extensionsPrototype;
  ir = builtins.fromJSON (builtins.readFile cfg.irFile);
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
    ];

    systemd.services = lib.listToAttrs (map mkService ir.services);
  };
}
