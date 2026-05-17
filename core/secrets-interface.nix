{
  config,
  lib,
  ...
}: let
  cfg = config.homelab.aiSecrets;
  baseDir = ../secrets/trusted/ai;
  # `builtins.pathExists (baseDir + "/" + fileName)` is unreliable when the
  # flake source is a dirty-tree store copy: the path coercion can yield a
  # store path that does not contain the requested file even when the file
  # exists in the flake source. `builtins.readDir` of `baseDir` resolves
  # against the same store entry the path literal lives in, so directory
  # membership is a reliable existence check.
  baseDirEntries =
    if builtins.pathExists baseDir
    then builtins.readDir baseDir
    else {};
  requests =
    lib.mapAttrs (
      name: req: let
        fileName = req.app + ".yaml";
        # Use string interpolation rather than `baseDir + "/" + fileName`:
        # `path + "/"` normalizes the trailing slash, so the subsequent
        # `+ fileName` concatenates with no separator (e.g. `aibeets.yaml`).
        sopsFile = baseDir + "/${fileName}";
      in
        req
        // {
          inherit fileName sopsFile;
          exists = builtins.hasAttr fileName baseDirEntries;
        }
    )
    cfg.requests;
in {
  options.homelab.aiSecrets = {
    requests = lib.mkOption {
      default = {};
      type = lib.types.attrsOf (lib.types.submodule ({name, ...}: {
        options = {
          app = lib.mkOption {
            type = lib.types.strMatching "^[a-z0-9-]+$";
            description = "Application name; encrypted file will be secrets/trusted/ai/<app>.yaml.";
          };

          key = lib.mkOption {
            type = lib.types.strMatching "^[A-Za-z0-9_.-]+$";
            default = name;
            description = "Key inside the app-specific SOPS file.";
          };

          owner = lib.mkOption {
            type = lib.types.str;
            default = "root";
          };

          group = lib.mkOption {
            type = lib.types.str;
            default = "root";
          };

          mode = lib.mkOption {
            type = lib.types.strMatching "^[0-7]{4}$";
            default = "0400";
          };

          path = lib.mkOption {
            type = lib.types.str;
            default = "/run/secrets/${name}";
          };

          restartUnits = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [];
          };

          reloadUnits = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [];
          };

          description = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Optional operator-facing description for the requested secret.";
          };

          requestedBy = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Optional logical owner of the request (for example an extension instance id).";
          };
        };
      }));
      description = "AI-managed secret metadata only; values stay in root-managed SOPS files under secrets/trusted/ai/.";
    };

    pending = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      description = "Requested secrets whose encrypted SOPS files do not exist yet.";
    };

    inventory = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      readOnly = true;
      description = "Read-only inventory of requested secrets, including pending/existing status and operator-facing metadata.";
    };
  };

  config = {
    homelab.aiSecrets.pending = lib.attrNames (lib.filterAttrs (_: req: !req.exists) requests);
    homelab.aiSecrets.inventory =
      lib.mapAttrs (
        name: req: {
          app = req.app;
          key = req.key;
          owner = req.owner;
          group = req.group;
          mode = req.mode;
          path = req.path;
          restartUnits = req.restartUnits;
          reloadUnits = req.reloadUnits;
          description = req.description;
          requestedBy = req.requestedBy;
          fileName = req.fileName;
          exists = req.exists;
        }
      )
      requests;

    sops.secrets = lib.mapAttrs' (
      name: req:
        lib.nameValuePair name {
          sopsFile = req.sopsFile;
          key = req.key;
          owner = req.owner;
          group = req.group;
          mode = req.mode;
          path = req.path;
          restartUnits = req.restartUnits;
          reloadUnits = req.reloadUnits;
        }
    ) (lib.filterAttrs (_: req: req.exists) requests);
  };
}
