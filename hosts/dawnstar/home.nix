{
  config,
  lib,
  pkgs,
  home-manager-core,
  home-manager-extensions,
  ...
}: let
  homeSettings = import ./home-settings.nix;
  agentTrackerRegistriesJson = builtins.toJSON homeSettings.agent-tracker.registries;
  systemdQuotedAgentTrackerRegistriesJson = ''"AGENT_REGISTRIES_JSON=${builtins.replaceStrings ["\\" "\""] ["\\\\" "\\\""] agentTrackerRegistriesJson}"'';
  agentWrapperPackage = import "${home-manager-core}/modules/scripts/agent-wrapper-package.nix" {
    inherit pkgs config;
  };
  agentCommunicatorTui = pkgs.buildGoModule {
    pname = "agent-communicator";
    version = "0.1.0";
    src = "${home-manager-core}/agent-communicator-tui";
    vendorHash = "sha256-TUbaUoqDZoQTkcOMtoE/FlAiqkWN+x49JeGkDguh2UU=";
    ldflags = ["-X main.version=0.1.0"];
  };
in {
  imports = [
    home-manager-core.homeManagerModules.default
    home-manager-extensions.homeManagerModules.ai-agents
  ];

  home.username = "tanmay";
  home.homeDirectory = "/home/tanmay";
  home.stateVersion = lib.mkForce "25.05";
  targets.genericLinux.enable = lib.mkForce false;

  # Dawnstar carries a registry-aware wrapper until home-manager-core's
  # agent-communicator launcher supports AGENT_REGISTRIES_JSON directly.
  programs.agent-communicator.enable = false;

  # Keep Dawnstar on C-a even when tracking home-manager-core main revisions
  # that do not yet expose the tmuxShortcut userSettings option.
  programs.tmux.shortcut = lib.mkForce "a";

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

  xdg.configFile."agent-communicator/prompts/test.md".text = ''
    Please summarize the current status and list any next actions.
  '';

  # home-manager-core currently renders JSON registry environment values without
  # systemd quoting. Add a quoted override so the new multi-registry setting is
  # valid at runtime while avoiding the deprecated AGENT_REGISTRY_URL path.
  systemd.user.services.agent-tracker.Service.Environment = lib.mkAfter [
    systemdQuotedAgentTrackerRegistriesJson
    "TMUX_TMPDIR=/run/user/1000"
  ];

  home.packages = [
    pkgs.fuzzel
    agentCommunicatorTui
    (pkgs.writeShellApplication {
      name = "agent-communicator";
      runtimeInputs = [agentWrapperPackage];
      text = ''
        export AGENT_REGISTRIES_JSON=${pkgs.lib.escapeShellArg agentTrackerRegistriesJson}
        export SUGGESTED_AGENT_NAME="''${SUGGESTED_AGENT_NAME:-agent-communicator}"
        export AGENT_ID="''${AGENT_ID:-00000000-0000-5000-8000-000000000001}"
        mkdir -p "''${XDG_CONFIG_HOME:-$HOME/.config}/agent-communicator/prompts"
        exec agent-wrapper ${agentCommunicatorTui}/bin/agent-communicator-tui --no-notify-with-send-keys "$@"
      '';
    })
  ];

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
