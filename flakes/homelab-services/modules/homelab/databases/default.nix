{
  config,
  lib,
  ...
}: let
  cfg = config.homelab.core.data.databases;
in {
  options.homelab.databases.postgresql = {
    enable = lib.mkEnableOption "shared PostgreSQL instance for homelab services";

    databases = lib.mkOption {
      type = lib.types.listOf (lib.types.submodule ({...}: {
        options = {
          name = lib.mkOption {
            type = lib.types.str;
            description = "Database name.";
          };
          owner = lib.mkOption {
            type = lib.types.str;
            description = "Role that owns the database.";
          };
        };
      }));
      default = [];
      description = "Databases to create and their owners.";
      example = lib.literalExpression ''
        [
          { name = "hass"; owner = "hass"; }
        ]
      '';
    };

    roles = lib.mkOption {
      type = lib.types.listOf (lib.types.submodule ({...}: {
        options = {
          name = lib.mkOption {
            type = lib.types.str;
            description = "Role name.";
          };
        };
      }));
      default = [];
      description = "Roles to ensure exist (used as database owners).";
      example = lib.literalExpression ''[ { name = "hass"; } ]'';
    };
  };

  config = lib.mkIf cfg.postgresql.enable {
    homelab.backups.postgresql.enable = lib.mkDefault true;

    services.postgresql = {
      enable = true;
      ensureDatabases = map (d: d.name) cfg.postgresql.databases;
      ensureUsers =
        map (r: {
          name = r.name;
        })
        cfg.postgresql.roles
        ++ map (d: {
          name = d.owner;
          ensureDBOwnership = true;
        })
        cfg.postgresql.databases;
    };
  };
}
