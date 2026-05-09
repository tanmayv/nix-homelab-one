{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.homelab.backups;

  itemModule = {name, ...}: {
    options = {
      label = lib.mkOption {
        type = lib.types.str;
        default = name;
        description = "Human-friendly label for this backup item.";
      };

      paths = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Filesystem paths that must be backed up for this item.";
      };

      exclude = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Restic exclude patterns specific to this item.";
      };

      services = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Related systemd units or service names for recovery reference.";
      };

      requiredSecrets = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Runtime secret paths or secret identifiers required to restore this item.";
      };

      recoveryNotes = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Short recovery notes explaining how to restore this item.";
      };
    };
  };

  itemValues = lib.attrValues cfg.items;
  combinedPaths = lib.unique (cfg.extraPaths ++ lib.concatMap (item: item.paths) itemValues);
  combinedExclude = lib.unique (cfg.exclude ++ lib.concatMap (item: item.exclude) itemValues);

  manifest = {
    host = config.networking.hostName;
    generatedFrom = "homelab.backups";
    paths = combinedPaths;
    exclude = combinedExclude;
    items =
      lib.mapAttrs (_: item: {
        label = item.label;
        paths = item.paths;
        exclude = item.exclude;
        services = item.services;
        requiredSecrets = item.requiredSecrets;
        recoveryNotes = item.recoveryNotes;
      })
      cfg.items;
  };

  postgresDumpScript = pkgs.writeShellScript "homelab-postgresql-backup" ''
    set -euo pipefail

    out_dir=${lib.escapeShellArg cfg.postgresql.dumpDir}
    tmp_file="$out_dir/all.sql.gz.tmp"
    final_file="$out_dir/all.sql.gz"

    mkdir -p "$out_dir"
    umask 0077

    ${config.services.postgresql.package}/bin/pg_dumpall --clean --if-exists \
      | ${pkgs.gzip}/bin/gzip -9 > "$tmp_file"

    mv "$tmp_file" "$final_file"
  '';

  manifestTool = pkgs.writeShellScriptBin "homelab-backup-manifest" ''
    exec ${pkgs.jq}/bin/jq . /etc/homelab-backups/manifest.json
  '';
in {
  options.homelab.backups = {
    enable = lib.mkEnableOption "Declarative backup inventory and optional restic backup jobs";

    extraPaths = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "Extra filesystem paths to back up outside registered backup items.";
    };

    exclude = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "Global restic exclude patterns.";
    };

    items = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule itemModule);
      default = {};
      description = "Named backup inventory items. Service modules should self-register state and recovery requirements here.";
    };

    paths = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      description = "Derived combined backup paths from extraPaths and all backup items.";
    };

    excludes = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      description = "Derived combined restic exclude patterns.";
    };

    postgresql = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = config.services.postgresql.enable or false;
        description = "Generate logical PostgreSQL dumps for backup and recovery.";
      };

      dumpDir = lib.mkOption {
        type = lib.types.str;
        default = "/var/backup/postgresql";
        description = "Directory where PostgreSQL logical dumps are written before backup.";
      };
    };

    restic = {
      enable = lib.mkEnableOption "restic backup job generated from the backup inventory";

      name = lib.mkOption {
        type = lib.types.str;
        default = "homelab";
        description = "Name of the generated services.restic.backups.<name> job.";
      };

      initialize = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Whether to initialize the restic repository if it does not exist.";
      };

      repository = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Restic repository target, e.g. /mnt/nas/data/restic/dawnstar or sftp:user@nas:/repo.";
      };

      repositoryFile = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "File containing the restic repository location.";
      };

      passwordFile = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Password file for the restic repository.";
      };

      environmentFile = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Optional environment file for repository credentials such as RESTIC_REPOSITORY and RESTIC_PASSWORD_FILE.";
      };

      timerOnCalendar = lib.mkOption {
        type = lib.types.str;
        default = "daily";
        description = "systemd OnCalendar schedule for the restic backup job.";
      };

      pruneOpts = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "--keep-daily 7"
          "--keep-weekly 5"
          "--keep-monthly 12"
        ];
        description = "Retention arguments for restic forget --prune.";
      };

      checkOpts = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = ["--read-data-subset=5%"];
        description = "Options for restic check run after backup.";
      };
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      homelab.backups.paths = combinedPaths;
      homelab.backups.excludes = combinedExclude;

      environment.etc."homelab-backups/manifest.json".text = builtins.toJSON manifest;
      environment.systemPackages = [manifestTool];

      assertions = [
        {
          assertion = combinedPaths != [];
          message = "homelab.backups.enable requires at least one backup path or item.";
        }
      ];
    }

    (lib.mkIf cfg.postgresql.enable {
      assertions = [
        {
          assertion = config.services.postgresql.enable or false;
          message = "homelab.backups.postgresql.enable requires services.postgresql.enable.";
        }
      ];

      systemd.tmpfiles.rules = ["d ${cfg.postgresql.dumpDir} 0700 postgres postgres -"];

      systemd.services.homelab-postgresql-backup = {
        description = "Create logical PostgreSQL dumps for homelab backups";
        serviceConfig = {
          Type = "oneshot";
          User = "postgres";
          Group = "postgres";
          ExecStart = postgresDumpScript;
        };
      };

      homelab.backups.items.postgresql-dumps = lib.mkDefault {
        label = "postgresql logical dumps";
        paths = [cfg.postgresql.dumpDir];
        services = ["postgresql.service"];
        recoveryNotes = [
          "Restore by recreating the host, enabling PostgreSQL, then importing ${cfg.postgresql.dumpDir}/all.sql.gz into the local cluster."
          "Prefer restoring logical dumps over raw PostgreSQL data directories for simpler cross-generation recovery."
        ];
      };
    })

    (lib.mkIf cfg.restic.enable {
      services.restic.backups.${cfg.restic.name} =
        {
          initialize = cfg.restic.initialize;
          paths = combinedPaths;
          exclude = combinedExclude;
          pruneOpts = cfg.restic.pruneOpts;
          checkOpts = cfg.restic.checkOpts;
          timerConfig = {
            OnCalendar = cfg.restic.timerOnCalendar;
            Persistent = true;
          };
          backupPrepareCommand =
            if cfg.postgresql.enable
            then "${pkgs.systemd}/bin/systemctl start --wait homelab-postgresql-backup.service"
            else null;
        }
        // lib.optionalAttrs (cfg.restic.repository != null) {
          repository = cfg.restic.repository;
        }
        // lib.optionalAttrs (cfg.restic.repositoryFile != null) {
          repositoryFile = cfg.restic.repositoryFile;
        }
        // lib.optionalAttrs (cfg.restic.passwordFile != null) {
          passwordFile = cfg.restic.passwordFile;
        }
        // lib.optionalAttrs (cfg.restic.environmentFile != null) {
          environmentFile = cfg.restic.environmentFile;
        };
    })
  ]);
}
