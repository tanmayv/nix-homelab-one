{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.homelab.core.operatorTools.neovim;
in {
  options.homelab.neovim = {
    enable = lib.mkEnableOption "Neovim";

    setDefaultEditor = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Set Neovim as the default editor and enable vim/vi aliases.";
    };

    extraPackages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = with pkgs; [
        fd
        git
        ripgrep
        curl
        unzip
        gcc
        gnumake
        nodejs
        python3
      ];
      description = "Extra packages that improve Neovim LSP/plugin tooling UX.";
    };
  };

  config = lib.mkIf cfg.enable {
    programs.neovim = {
      enable = true;
      defaultEditor = cfg.setDefaultEditor;
      viAlias = cfg.setDefaultEditor;
      vimAlias = cfg.setDefaultEditor;
      withPython3 = true;
      withNodeJs = true;
    };

    environment.systemPackages = cfg.extraPackages;
  };
}
