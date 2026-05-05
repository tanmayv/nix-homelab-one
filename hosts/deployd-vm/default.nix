{
  lib,
  pkgs,
  ...
}: {
  networking.hostName = "deployd-vm";
  system.stateVersion = "25.05";

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  boot.loader.grub.enable = false;
  fileSystems."/" = {
    device = "none";
    fsType = "tmpfs";
  };

  users.users.root.initialPassword = "root";
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = true;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "yes";
    };
  };

  services.nginx = {
    enable = true;
    defaultHTTPListenPort = 80;
    virtualHosts."deployd-vm.local" = {
      default = true;
      locations."/".return = "200 'deployd vm ok'";
      extraConfig = "add_header Content-Type text/plain;";
    };
  };

  homelab.deployd = {
    enable = true;
    allowedFlakePaths = [
      "/etc/nixos"
      "/tmp/nix-homelab-config"
      "/home/tanmay/nix-homelab-config"
    ];
    healthProfiles = [
      "base"
      "ingress"
    ];
    verifyAttempts = 3;
    verifyPollIntervalSeconds = 2;
    switchMode = "test";
    hostName = "deployd-vm";
  };

  environment.systemPackages = with pkgs; [
    curl
    git
    jq
  ];

  virtualisation.vmVariant = {
    virtualisation = {
      memorySize = 2048;
      graphics = false;
      forwardPorts = [
        {
          from = "host";
          host.port = 2222;
          guest.port = 22;
        }
        {
          from = "host";
          host.port = 8080;
          guest.port = 80;
        }
      ];
    };
  };
}
