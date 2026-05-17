{
  lib,
  pkgs,
  ...
}: let
  controlPlaneConfig = builtins.toJSON {
    bindAddress = "127.0.0.1";
    port = 9080;
    hostname = "deployd-vm";
    domain = null;
    leasesFile = "/var/lib/dnsmasq/dnsmasq.leases";
    deploydEnabled = true;
    deploydBin = "/run/current-system/sw/bin/homelab-deployd";
    journalctlBin = "${pkgs.systemd}/bin/journalctl";
    nixBin = "${pkgs.nix}/bin/nix";
    userManagedFile = "/etc/homelab/user-managed.nix";
    managedUsers = ["root"];
    defaultFlake = "/tmp/nix-homelab-config";
    confirmationTimeout = "10m";
    healthProfiles = ["base" "ingress"];
    services = [];
    dnsRecords = [];
    pendingSecrets = [];
    allowedLogUnits = ["homelab-deployd.service" "nginx.service"];
  };
in {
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

  environment.etc."homelab/user-managed.nix".text = "{}\n";
  environment.etc."homelab-control-plane/config.json".text = controlPlaneConfig;

  systemd.services.homelab-control-plane = {
    description = "Deployd VM control plane API";
    wantedBy = ["multi-user.target"];
    after = ["network-online.target" "homelab-deployd.service"];
    wants = ["network-online.target"];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${pkgs.python3}/bin/python3 ${../../core/control-plane.py} --config /etc/homelab-control-plane/config.json";
      Restart = "always";
      RestartSec = "3s";
      User = "root";
      Group = "root";
    };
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
