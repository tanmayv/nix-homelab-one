{
  config,
  lib,
  ...
}: let
  allCfg = config.homelab.userManaged;
  hostCfg = lib.attrByPath [config.networking.hostName] {} allCfg;
  sshCfg = hostCfg.ssh or {};
in {
  options.homelab.userManaged = lib.mkOption {
    default = {};
    description = "Host-specific declarative user-managed config edited by the dashboard.";
    type = lib.types.attrsOf (lib.types.submodule ({...}: {
      options = {
        domain = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Optional host-specific domain override.";
        };

        ssh = lib.mkOption {
          default = {};
          type = lib.types.attrsOf (lib.types.submodule ({...}: {
            options.authorizedKeys = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [];
              description = "Additional SSH authorized keys managed declaratively by the dashboard.";
            };
          }));
        };
      };
    }));
  };

  config = lib.mkMerge [
    (lib.mkIf (hostCfg ? domain && hostCfg.domain != null && (config.homelab.router.enable or false)) {
      homelab.router.domain = hostCfg.domain;
    })

    {
      users.users.root.openssh.authorizedKeys.keys = lib.mkAfter (lib.attrByPath ["root" "authorizedKeys"] [] sshCfg);
      users.users.tanmay.openssh.authorizedKeys.keys = lib.mkAfter (lib.attrByPath ["tanmay" "authorizedKeys"] [] sshCfg);
    }
  ];
}
