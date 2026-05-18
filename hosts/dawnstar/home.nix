{
  config,
  lib,
  pkgs,
  home-manager-core,
  home-manager-extensions,
  ...
}: {
  imports = [
    home-manager-core.homeManagerModules.default
    home-manager-extensions.homeManagerModules.ai-agents
  ];

  home.username = "tanmay";
  home.homeDirectory = "/home/tanmay";
  home.stateVersion = lib.mkForce "25.05";
  targets.genericLinux.enable = lib.mkForce false;

  programs.niri.settings = with config.lib.niri.actions; {
    input.keyboard.xkb = {
      layout = "us";
      variant = "";
    };

    layout.default-column-width.proportion = 0.75;

    binds."Alt+D" = {
      allow-inhibiting = false;
      action = spawn "fuzzel";
    };

    binds."Alt+T" = {
      allow-inhibiting = false;
      action = spawn "terminal";
    };

    binds."Alt+Shift+T" = {
      allow-inhibiting = false;
      action = spawn "foot";
    };

    binds."Alt+Q" = {
      allow-inhibiting = false;
      action = close-window;
    };

    binds."Alt+H" = {
      allow-inhibiting = false;
      action = focus-column-left;
    };

    binds."Alt+J" = {
      allow-inhibiting = false;
      action = focus-window-or-workspace-down;
    };

    binds."Alt+K" = {
      allow-inhibiting = false;
      action = focus-window-or-workspace-up;
    };

    binds."Alt+L" = {
      allow-inhibiting = false;
      action = focus-column-right;
    };
  };

  home.packages = [pkgs.fuzzel];

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    matchBlocks."*" = {};
    matchBlocks.vps = {
      hostname = "66.116.207.238";
      user = "tanmay";
      identityFile = "/home/tanmay/.ssh/ssh-ed25519-keyless_entry_vps";
      identitiesOnly = true;
    };
  };
}
