{
  pkgs,
  lib,
  nixosSystem,
  homelabModules,
  orchestrationModule,
}: let
  baseModules = [
    homelabModules.router
    homelabModules.firewall
    homelabModules.wireguard
    homelabModules.headscale
    orchestrationModule
  ];

  baseConfig = {
    networking.hostName = "headscale-dual-vpn-test";
    system.stateVersion = "26.05";

    homelab.router = {
      enable = true;
      lanAddress = "10.27.0.1/24";
      lanCidr = "10.27.0.0/24";
      upstreamInterface = "enp1s0";
      upstreamCidr = "192.0.2.0/24";
    };

    homelab.firewall = {
      enable = true;
      vpnCidr = "10.80.0.0/24";
      extraVpnTcpPorts = [443];
      extraVpnUdpPorts = [53];
    };

    homelab.wireguard = {
      enable = true;
      interfaceName = "wg0";
      address = ["10.80.0.2/24"];
      privateKeyFile = "/run/secrets/test-wg-key";
      peers = [];
    };
  };

  wireguardOnly =
    (nixosSystem {
      system = pkgs.stdenv.hostPlatform.system;
      modules = baseModules ++ [baseConfig];
    }).config;

  simpleVpsPublication =
    (nixosSystem {
      system = pkgs.stdenv.hostPlatform.system;
      modules =
        baseModules
        ++ [
          baseConfig
          {
            homelab.headscale = {
              enable = true;
              publicHost = "headscale.example.test";
              publication = {
                mode = "dedicated-tls-port";
                dedicatedTlsPort = 8443;
              };
            };
          }
        ];
    }).config;

  dualVpn =
    (nixosSystem {
      system = pkgs.stdenv.hostPlatform.system;
      modules =
        baseModules
        ++ [
          baseConfig
          {
            homelab.headscale = {
              enable = true;
              publicHost = "headscale.example.test";
              baseDomain = "tailnet.example.test";
              client = {
                enable = true;
                authKeyFile = "/run/secrets/headscale-dawnstar-preauth-key";
              };
            };
            homelab.firewall = {
              vpnCidrs = ["10.80.0.0/24" "100.64.0.0/10"];
              vpnInterfaces = ["wg0" "tailscale0"];
            };
            homelab.deployd = {
              enable = true;
              healthProfiles = ["base" "vpn"];
            };
          }
        ];
    }).config;

  deploydConfig = builtins.fromJSON (builtins.unsafeDiscardStringContext dualVpn.environment.etc."homelab-deployd/config.json".text);
  wireguardRules = wireguardOnly.networking.nftables.ruleset;
  dualRules = dualVpn.networking.nftables.ruleset;

  assertContains = name: needle: haystack:
    lib.asserts.assertMsg (lib.strings.hasInfix needle haystack) "${name}: missing ${needle}";

  assertEq = name: expected: actual:
    lib.asserts.assertMsg (expected == actual) "${name}: expected ${builtins.toJSON expected}, got ${builtins.toJSON actual}";

  assertions = [
    (assertEq "wireguard-only compatibility vpnCidrs" ["10.80.0.0/24"] wireguardOnly.homelab.firewall.vpnCidrs)
    (assertEq "wireguard-only compatibility vpnInterfaces" ["wg0"] wireguardOnly.homelab.firewall.vpnInterfaces)
    (assertEq "simple dedicated port serverUrl" "https://headscale.example.test:8443" simpleVpsPublication.homelab.headscale.serverUrl)
    (assertEq "simple dedicated port headscale setting" "https://headscale.example.test:8443" simpleVpsPublication.services.headscale.settings.server_url)
    (assertEq "simple publication does not open firewall by default" [] simpleVpsPublication.networking.firewall.allowedTCPPorts)
    (assertContains "wireguard-only DNS source" "10.80.0.0/24" wireguardRules)
    (assertContains "wireguard-only forward interface" ''iifname { "wg0" }'' wireguardRules)
    (assertContains "dual VPN tailnet CIDR" "100.64.0.0/10" dualRules)
    (assertContains "dual VPN tailscale interface" ''iifname { "wg0", "tailscale0" }'' dualRules)
    (assertEq "deployd vpn profile units" ["wg-quick-wg0.service" "headscale.service" "tailscaled.service"] deploydConfig.health.requiredServices.vpn)
    (assertEq "headscale server url" "https://headscale.example.test" dualVpn.services.headscale.settings.server_url)
    (assertEq "tailscale login server flag" ["--login-server=https://headscale.example.test"] dualVpn.services.tailscale.extraUpFlags)
    (assertEq "tailscale auth key path" "/run/secrets/headscale-dawnstar-preauth-key" dualVpn.services.tailscale.authKeyFile)
  ];

  proof = builtins.deepSeq assertions {
    wireguardVpnCidrs = wireguardOnly.homelab.firewall.vpnCidrs;
    simplePublicationServerUrl = simpleVpsPublication.homelab.headscale.serverUrl;
    dualVpnCidrs = dualVpn.homelab.firewall.vpnCidrs;
    dualVpnInterfaces = dualVpn.homelab.firewall.vpnInterfaces;
    deploydVpnUnits = deploydConfig.health.requiredServices.vpn;
  };
in
  pkgs.writeText "headscale-dual-vpn-eval.json" (builtins.toJSON proof)
