{ pkgs, lib, nixosSystem, dawnstarConfig, sopsModule, compatModule, coreInterfaceModule, secretsInterfaceModule, homelabModules }:
let
  testPort = 43123;
  testConfig = (nixosSystem {
    system = pkgs.stdenv.hostPlatform.system;
    modules = [
      sopsModule
      compatModule
      coreInterfaceModule
      secretsInterfaceModule
      homelabModules.router
      homelabModules.firewall
      {
        networking.hostName = "compat-test";

        homelab.core.network.router.domain = "example.test";
        homelab.extension.firewallRequests.lanTcpPorts = [ testPort ];
        homelab.core.secrets.requests.test-secret = {
          app = "test-app";
          key = "test_key";
          owner = "root";
          group = "root";
          mode = "0400";
          path = "/run/secrets/test-secret";
          restartUnits = [ ];
          reloadUnits = [ ];
        };
      }
    ];
  }).config;

  assertEq = name: expected: actual:
    lib.asserts.assertMsg (expected == actual) "${name} mismatch";

  assertJsonEq = name: expected: actual:
    lib.asserts.assertMsg (builtins.toJSON expected == builtins.toJSON actual) "${name} mismatch";

  _ = [
    (assertEq "dawnstar core.network.router.domain" dawnstarConfig.homelab.router.domain dawnstarConfig.homelab.core.network.router.domain)
    (assertJsonEq "dawnstar core.network.firewall.extraLanTcpPorts" dawnstarConfig.homelab.firewall.extraLanTcpPorts dawnstarConfig.homelab.core.network.firewall.extraLanTcpPorts)
    (assertJsonEq "dawnstar core.publish.services" dawnstarConfig.homelab.services.services dawnstarConfig.homelab.core.publish.services)
    (assertJsonEq "dawnstar core.publish.apps" dawnstarConfig.homelab.services.apps dawnstarConfig.homelab.core.publish.apps)
    (assertJsonEq "dawnstar extension.firewallRequests" dawnstarConfig.homelab.aiFirewall dawnstarConfig.homelab.extension.firewallRequests)
    (assertJsonEq "dawnstar core.secrets.requests" dawnstarConfig.homelab.aiSecrets.requests dawnstarConfig.homelab.core.secrets.requests)
    (assertJsonEq "dawnstar core.secrets.pending" dawnstarConfig.homelab.aiSecrets.pending dawnstarConfig.homelab.core.secrets.pending)
    (assertJsonEq "dawnstar core.secrets.inventory" dawnstarConfig.homelab.aiSecrets.inventory dawnstarConfig.homelab.core.secrets.inventory)
    (assertJsonEq "dawnstar core.deployd" dawnstarConfig.homelab.deployd dawnstarConfig.homelab.core.deployd)
    (assertJsonEq "dawnstar core.controlPlane" dawnstarConfig.homelab.controlPlane dawnstarConfig.homelab.core.controlPlane)
    (assertJsonEq "dawnstar core.backups" dawnstarConfig.homelab.backups dawnstarConfig.homelab.core.backups)
    (assertEq "set core.network.router.domain lowers to legacy router.domain" "example.test" testConfig.homelab.router.domain)
    (assertEq "set extension.firewallRequests.lanTcpPorts lowers to legacy aiFirewall" [ testPort ] testConfig.homelab.aiFirewall.lanTcpPorts)
    (assertEq "set core.secrets.requests lowers to legacy aiSecrets.requests" "test-app" testConfig.homelab.aiSecrets.requests.test-secret.app)
    (assertEq "set core.secrets.requests updates pending" [ "test-secret" ] testConfig.homelab.aiSecrets.pending)
    (assertEq "set core.secrets.inventory mirrors legacy inventory" "test-app" testConfig.homelab.core.secrets.inventory.test-secret.app)
  ];
in
  pkgs.runCommand "namespace-compat-eval" {} ''
    touch $out
  ''
