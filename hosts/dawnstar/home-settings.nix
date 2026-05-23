{
  system = "x86_64-linux";
  username = "tanmay";
  config-location = "/home/tanmay/nix-homelab-one";
  local_agent_knowledge_dir = "/home/tanmay/agent_knowledge";
  local_agent_knowledge_create_command = "";
  editor = "nvim";
  preferred-scripting-language = "NuShell";

  enable_bash_over_zsh = false;
  enable-ai-workflow = true;
  # dawnstar already provides the host neovim setup separately; only use
  # home-manager-core's shell/tmux/agent-tracker modules here.
  enable-neovim = false;
  enable-tasks = false;
  enable-tmux-on-ssh = true;
  tmuxShortcut = "a";
  auto-switch-workspace-on-cd = false;
  auto-switch-workspace-on-hgd = true;
  import-extras = true;
  enable-smart-cd = true;
  smart-cd-max-parents = 4;
  enable-cd-verbose = true;
  enable-auto-codesearch-with-cd = true;
  sessionizerMaxDirLength = 25;
  sessionizerSearchPaths = [
    "/home/tanmay"
    "/home/tanmay/nix-homelab-one"
  ];

  enable-agent-tracker = true;
  agent-tracker = {
    registries = [
      {
        name = "default";
        url = "https://agents.mundus.in";
        token-file = null;
      }
    ];
    http-port = 19876;
    registry-heartbeat-seconds = 30;
    enable-reliable-send-keys = true;
  };
  enable-skill-publishing = false;
  skill-publishing.target-path = "//depot/configs/users/$USER/_agents/skills";

  ai_features = {
    enable_agent_knowledge = true;
    enable_ai_ssa_creator_skill = true;
    enable_tmux_based_agent_comms = true;
  };
}
