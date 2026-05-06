{...}: {
  home-manager.useGlobalPkgs = true;
  home-manager.useUserPackages = true;
  home-manager.backupFileExtension = "hm-bak";

  home-manager.users.tanmay = {
    config,
    pkgs,
    ...
  }: {
    home.stateVersion = "25.05";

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

    programs.tmux = {
      enable = true;
      # Keep touch scrolling usable in ttyd/mobile browsers.
      mouse = false;
    };

    programs.zsh = {
      enable = true;
      profileExtra = ''
        if [ -z "''${TMUX-}" ]; then
          p=$PPID
          while [ "$p" -gt 1 ] 2>/dev/null; do
            comm=$(ps -o comm= -p "$p" 2>/dev/null | tr -d ' ')
            if [ "$comm" = ttyd ] || [ "$comm" = login ] || [ "$comm" = agetty ]; then
              exec ${pkgs.tmux}/bin/tmux new-session -A -s main
            fi
            p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
            [ -n "$p" ] || break
          done
        fi
      '';
    };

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
  };
}
