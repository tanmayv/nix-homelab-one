{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.homelab.core.security.gpgAgent;
  userHome =
    if cfg.homeDirectory != null
    then cfg.homeDirectory
    else if (lib.hasAttr cfg.user config.users.users) && ((config.users.users.${cfg.user}.home or null) != null)
    then config.users.users.${cfg.user}.home
    else "/home/${cfg.user}";
  gnupgDir = "${userHome}/.gnupg";
in {
  options.homelab.gpgAgent = {
    enable = lib.mkEnableOption "gpg-agent + pcscd for YubiKey-backed GPG keys";

    user = lib.mkOption {
      type = lib.types.str;
      default = "tanmay";
      description = "User to configure ~/.gnupg dotfiles for.";
    };

    group = lib.mkOption {
      type = lib.types.str;
      default = "users";
      description = "Primary group for the ~/.gnupg directory.";
    };

    homeDirectory = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional home directory override for the configured user.";
    };

    installDotfiles = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install gpg/scdaemon config files into ~/.gnupg with safe permissions.";
    };

    enableSshSupport = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Expose an SSH agent socket from gpg-agent.";
    };

    pinentryPackage = lib.mkOption {
      type = lib.types.package;
      default = pkgs.pinentry-curses;
      description = "Pinentry implementation used by gpg-agent.";
    };

    addUdevRules = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install udev rules/tools for YubiKey smartcard support.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = !cfg.installDotfiles || (cfg.user != "");
        message = "homelab.gpgAgent.user must be set when installDotfiles is enabled.";
      }
    ];

    programs.gnupg.agent = {
      enable = true;
      enableSSHSupport = cfg.enableSshSupport;
      pinentryPackage = cfg.pinentryPackage;
    };

    services.pcscd.enable = true;
    services.udev.packages = lib.mkIf cfg.addUdevRules [pkgs.yubikey-personalization];

    environment.systemPackages = [
      pkgs.gnupg
      cfg.pinentryPackage
    ];

    systemd.tmpfiles.rules = lib.mkIf cfg.installDotfiles [
      "d ${gnupgDir} 0700 ${cfg.user} ${cfg.group} -"
      # Match ~/nix-config: link individual files instead of linking the whole
      # directory, so GnuPG can still create runtime state/lock files.
      "L+ ${gnupgDir}/gpg.conf - ${cfg.user} ${cfg.group} - ${./dotfiles/gpg.conf}"
      "L+ ${gnupgDir}/scdaemon.conf - ${cfg.user} ${cfg.group} - ${./dotfiles/scdaemon.conf}"
    ];
  };
}
