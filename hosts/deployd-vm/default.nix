{
  lib,
  pkgs,
  ...
}: let
  fakeFulfillSecret = pkgs.writeShellScriptBin "fake-fulfill-secret" ''
    set -euo pipefail
    secret_name="$1"
    mode="''${2-}"
    if [ "$mode" != "--stdin" ]; then
      echo "expected --stdin" >&2
      exit 2
    fi
    secret_value="$(cat)"
    mkdir -p /tmp/fake-secret-state
    printf '%s' "$secret_value" > "/tmp/fake-secret-state/$secret_name.value"
    printf '{"secretName":"%s","length":%s}\n' "$secret_name" "$(printf '%s' "$secret_value" | wc -c)" > "/tmp/fake-secret-state/$secret_name.json"
    if [ -n "''${AI_SECRETS_DIRECTORY:-}" ] && [ -n "''${AI_SECRET_FILE_NAME:-}" ]; then
      mkdir -p "$AI_SECRETS_DIRECTORY"
      printf 'fulfilled\n' > "$AI_SECRETS_DIRECTORY/$AI_SECRET_FILE_NAME"
    fi
    if [ -n "''${AI_SECRET_RUNTIME_PATH:-}" ]; then
      mkdir -p "$(dirname "$AI_SECRET_RUNTIME_PATH")"
      printf 'fulfilled\n' > "$AI_SECRET_RUNTIME_PATH"
    fi
  '';
  controlPlanePython = pkgs.python3.withPackages (ps: [ps.jsonschema]);
  controlPlaneConfig = builtins.toJSON {
    bindAddress = "127.0.0.1";
    port = 9080;
    hostname = "deployd-vm";
    domain = null;
    leasesFile = "/var/lib/dnsmasq/dnsmasq.leases";
    deploydEnabled = true;
    deploydBin = "/run/current-system/sw/bin/homelab-deployd";
    journalctlBin = "${pkgs.systemd}/bin/journalctl";
    systemctlBin = "${pkgs.systemd}/bin/systemctl";
    nixBin = "${pkgs.nix}/bin/nix";
    userManagedFile = "/etc/homelab/user-managed.nix";
    managedUsers = ["root"];
    defaultFlake = "/tmp/nix-homelab-config";
    confirmationTimeout = "10m";
    healthProfiles = ["base" "ingress"];
    fulfillSecretScript = "${fakeFulfillSecret}/bin/fake-fulfill-secret";
    aiSecretsDirectory = "/tmp/fake-ai-secrets";
    services = [];
    dnsRecords = [];
    pendingSecrets = ["wellness-app-env"];
    secretInventory = {
      "forgejo-initial-admin-password" = {
        app = "forgejo";
        description = "bootstrap admin password";
        requestedBy = null;
        exists = true;
        owner = "root";
        group = "root";
        mode = "0400";
        path = "/run/secrets/forgejo-initial-admin-password";
        fileName = "forgejo.yaml";
        restartUnits = ["forgejo-bootstrap-admin.service"];
      };
      "wellness-app-env" = {
        app = "extension-wellness-main";
        description = "runtime <unsafe> & blob";
        requestedBy = "wellness-main";
        exists = false;
        owner = "root";
        group = "root";
        mode = "0400";
        path = "/run/secrets/wellness-app-env";
        fileName = "extension-wellness-main.yaml";
        restartUnits = ["extension-wellness-main-app.service"];
      };
    };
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

  system.activationScripts.deployd-vm-secret-fixtures = ''
    mkdir -p /tmp/fake-ai-secrets /run/secrets
    touch /tmp/fake-ai-secrets/forgejo.yaml
    printf 'present\n' > /run/secrets/forgejo-initial-admin-password
  '';

  systemd.services.homelab-control-plane = {
    description = "Deployd VM control plane API";
    wantedBy = ["multi-user.target"];
    after = ["network-online.target" "homelab-deployd.service"];
    wants = ["network-online.target"];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${controlPlanePython}/bin/python3 ${../../core/control-plane.py} --config /etc/homelab-control-plane/config.json";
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
    fakeFulfillSecret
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
