{
  config,
  lib,
  pkgs,
  ...
}: let
  vpsRootSecretFile = ../../secrets/trusted/vps.yaml;
  hasVpsRootSecret = builtins.pathExists vpsRootSecretFile;
  wgInterface = config.homelab.wireguard.interfaceName or "wg0";
  wgQuickUnit = "wg-quick-${wgInterface}";
  publicServices = config.homelab.services.publicHosts or [];
  proxiedDomainsExpr =
    if publicServices == []
    then "false"
    else lib.concatMapStringsSep " || " (domain: "is(${domain})") publicServices;
in {
  imports = [
    ./users.nix
  ];

  networking.hostName = "vps";
  system.stateVersion = "25.05";

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # Allow routing between WireGuard peers (e.g. iPhone -> dawnstar LAN/services).
  boot.kernel.sysctl."net.ipv4.ip_forward" = true;

  # Defaults to keep the flake evaluatable without a VPS-specific
  # hardware-configuration.nix; override these in ./hosts/vps/hardware-configuration.nix.
  boot.loader.grub = {
    enable = lib.mkDefault true;
    devices = lib.mkDefault ["/dev/sda"];
    efiSupport = lib.mkDefault true;
    efiInstallAsRemovable = lib.mkDefault true;
  };

  # Filesystems live in `hosts/vps/hardware-configuration.nix`.

  programs.zsh.enable = true;

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      AllowTcpForwarding = "no";
      X11Forwarding = false;
      PermitTunnel = "no";
      MaxAuthTries = 3;
      LoginGraceTime = "30s";
      PermitRootLogin = "prohibit-password";
    };
  };

  # Emergency mode uses local root authentication; set a root password hash via sops
  # so root isn’t locked. This is optional until you create secrets/trusted/vps.yaml.
  sops.secrets.vps_root_hashed_password = lib.mkIf hasVpsRootSecret {
    sopsFile = vpsRootSecretFile;
    key = "root_hashed_password";
    owner = "root";
    group = "root";
    mode = "0400";
  };
  users.users.root.hashedPasswordFile =
    lib.mkIf hasVpsRootSecret config.sops.secrets.vps_root_hashed_password.path;

  # Allow root SSH key login (still no passwords) as a backup access path.
  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAwX+q71xjtrNX6x9bOcmIjD/vVVGp1CqiSHfXpzeiI2 KEYLESS ENTRY VPS"
  ];

  services.fail2ban = {
    enable = true;
    banaction = "nftables-multiport";
    bantime = "1h";
    maxretry = 5;
    jails = {
      DEFAULT.settings = {
        findtime = "10m";
      };
      sshd = {
        enabled = true;
        settings = {
          backend = "systemd";
          port = "ssh";
        };
      };
    };
  };

  homelab.edgeFirewall = {
    enable = true;
    allowSsh = true;
    cloudflareOnlyTcpPorts = [80 443];
    extraAllowedUdpPorts = [51820];
  };

  # Public 80/443 -> WireGuard -> dawnstar 80/443 (TLS terminates on dawnstar).
  homelab.edgeHttpsGateway = {
    enable = true;
    upstreamHost = "10.80.0.2";
  };

  systemd.tmpfiles.rules = lib.mkAfter ["d /var/lib/wireguard 0700 root root -"];

  # Decrypt sops secrets using the VPS host SSH key (no extra key file needed).
  sops.age.sshKeyPaths = ["/etc/ssh/ssh_host_ed25519_key"];

  homelab.secrets = {
    enable = true;
    defaultSopsFile = ../../secrets/trusted/cloudflare.yaml;
    cloudflare.enable = true;
  };

  homelab.services = {
    integrations.proxy.enable = false;
    integrations.serviceRegistry.enable = false;
  };

  # Keep public Cloudflare DNS on the public edge host, using the native NixOS
  # Cloudflare DDNS module instead of a custom curl/jq sync script on dawnstar.
  services.cloudflare-ddns = {
    enable = true;
    credentialsFile = config.homelab.secrets.cloudflare.credentialsFile;
    domains = publicServices ++ ["vps.mundus.in"];
    provider.ipv6 = "none";
    updateCron = "@every 30m";
    ttl = 1;
    # Public services should be proxied (orange cloud); vps.mundus.in must stay
    # DNS-only so SSH reaches this host directly.
    proxied = proxiedDomainsExpr;
  };

  # Ensure the WireGuard unit has no hard dependency on any sops systemd unit.
  # Secrets are materialized during activation; as long as `privateKeyFile` exists,
  # wg-quick can start.
  systemd.services.${wgQuickUnit} = lib.mkIf config.homelab.wireguard.enable {
    after = lib.mkForce ["network-online.target" "nss-lookup.target"];
    wants = lib.mkForce ["network-online.target"];
    requires = lib.mkForce [];
  };

  sops.secrets.vps_wg0_private_key = lib.mkIf config.homelab.wireguard.enable {
    sopsFile = ../../secrets/trusted/wireguard.yaml;
    key = "vps_wg0_private_key";
    owner = "root";
    group = "root";
    mode = "0400";
    path = "/var/lib/wireguard/wg0.key";
  };

  homelab.wireguard = {
    enable = true;
    interfaceName = "wg0";
    address = ["10.80.0.1/24"];
    listenPort = 51820;
    privateKeyFile = "/var/lib/wireguard/wg0.key";
    peers = [
      {
        publicKey = "RroWxPQ9bmVeqdNbsUcHZm2oAihws2roC/1IIzi6biI=";
        allowedIPs = [
          "10.80.0.2/32"
          # Route homelab LAN DNS + services via dawnstar over the tunnel.
          "10.27.0.0/24"
          "192.168.0.200/32"
        ];
        persistentKeepalive = 25;
      }
      {
        # Tanmay 17Pro (iPhone)
        publicKey = "J1Le72tRd9OdvCcWi+hXo6UGwjC3YkMnl4Y9oBtxZGk=";
        allowedIPs = ["10.80.0.3/32"];
        persistentKeepalive = null;
      }
    ];
  };

  environment.systemPackages = with pkgs; [
    curl
    dnsutils
    vim
  ];
}
