{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.homelab.core.storage.nas;

  shareType = lib.types.submodule ({name, ...}: {
    options = {
      remote = lib.mkOption {
        type = lib.types.str;
        description = "Remote NFS export, e.g. nas.mundus.in:/Volume3/media.";
        example = "nas.mundus.in:/Volume3/media";
      };

      mountPoint = lib.mkOption {
        type = lib.types.str;
        default = "/mnt/nas/${name}";
        description = "Local mount point.";
        example = "/mnt/nas/media";
      };

      fsType = lib.mkOption {
        type = lib.types.enum ["nfs"];
        default = "nfs";
        description = "Filesystem type for this NAS share.";
      };

      options = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Extra mount options appended after the module defaults.";
      };
    };
  });

  defaultNfsOptions = [
    "_netdev"
    "nofail"
    "noauto"
    "x-systemd.automount"
    "x-systemd.idle-timeout=10min"
    "x-systemd.device-timeout=5s"
    "x-systemd.mount-timeout=10s"
    "nfsvers=4.2"
    "proto=tcp"
    # Prefer returning I/O errors over hanging indefinitely when the optional NAS disappears.
    "soft"
    "timeo=50"
    "retrans=2"
  ];
in {
  options.homelab.nas = {
    enable = lib.mkEnableOption "Optional NAS mounts";

    shares = lib.mkOption {
      type = lib.types.attrsOf shareType;
      default = {};
      description = "NAS shares to mount using systemd automounts.";
      example = lib.literalExpression ''
        {
          media = {
            remote = "nas.mundus.in:/Volume3/media";
            mountPoint = "/mnt/nas/media";
          };
        }
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [pkgs.nfs-utils];
    boot.supportedFilesystems = ["nfs"];

    fileSystems = lib.mapAttrs' (_: share:
      lib.nameValuePair share.mountPoint {
        device = share.remote;
        fsType = share.fsType;
        options = defaultNfsOptions ++ share.options;
      })
    cfg.shares;
  };
}
