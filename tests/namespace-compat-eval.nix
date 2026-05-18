{ pkgs, lib, nixosSystem, dawnstarConfig, sopsModule, compatModule, compatEdgeModule, compatExtensionsModule, coreInterfaceModule, secretsInterfaceModule, controlPlaneModule, homelabModules }:
let
  testPort = 43123;
  testSopsFile = ./fixtures/extensions/instance.sample.json;

  coreCompatConfig = (nixosSystem {
    system = pkgs.stdenv.hostPlatform.system;
    modules = [
      sopsModule
      compatModule
      coreInterfaceModule
      secretsInterfaceModule
      homelabModules.router
      homelabModules.firewall
      homelabModules.netns
      homelabModules.wireguard
      homelabModules.lan-https-proxy
      homelabModules.service-registry
      homelabModules.services
      homelabModules.secrets
      homelabModules.backups
      controlPlaneModule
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
        homelab.core.secrets.materialization.defaultSopsFile = testSopsFile;
      }
    ];
  }).config;

  extensionCompatConfig = (nixosSystem {
    system = pkgs.stdenv.hostPlatform.system;
    modules = [
      compatExtensionsModule
      ({lib, ...}: {
        options.homelab.extensionsPrototype.irFile = lib.mkOption {
          type = lib.types.nullOr lib.types.path;
          default = null;
        };
      })
      {
        homelab.extension.prototype.irFile = testSopsFile;
      }
    ];
  }).config;

  edgeCompatConfig = (nixosSystem {
    system = pkgs.stdenv.hostPlatform.system;
    modules = [
      compatEdgeModule
      homelabModules.edge-firewall
      homelabModules.edge-https-gateway
      {
        homelab.core.edge.firewall.allowSsh = false;
      }
    ];
  }).config;

  assertEq = name: expected: actual:
    lib.asserts.assertMsg (expected == actual) "${name} mismatch";

  assertJsonEq = name: expected: actual:
    lib.asserts.assertMsg (builtins.toJSON expected == builtins.toJSON actual) "${name} mismatch";

  assertions = [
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
    (assertEq "set core.network.router.domain lowers to legacy router.domain" "example.test" coreCompatConfig.homelab.router.domain)
    (assertEq "set extension.firewallRequests.lanTcpPorts lowers to legacy aiFirewall" [ testPort ] coreCompatConfig.homelab.aiFirewall.lanTcpPorts)
    (assertEq "set core.secrets.requests lowers to legacy aiSecrets.requests" "test-app" coreCompatConfig.homelab.aiSecrets.requests.test-secret.app)
    (assertEq "set core.secrets.requests updates pending" [ "test-secret" ] coreCompatConfig.homelab.aiSecrets.pending)
    (assertEq "set core.secrets.inventory mirrors legacy inventory" "test-app" coreCompatConfig.homelab.core.secrets.inventory.test-secret.app)
    (assertEq "set core.secrets.materialization lowers to legacy secrets.defaultSopsFile" (toString testSopsFile) (toString coreCompatConfig.homelab.secrets.defaultSopsFile))
    (assertEq "set extension.prototype lowers to legacy extensionsPrototype.irFile" (toString testSopsFile) (toString extensionCompatConfig.homelab.extensionsPrototype.irFile))
    (assertEq "set core.edge.firewall lowers to legacy edgeFirewall.allowSsh" false edgeCompatConfig.homelab.edgeFirewall.allowSsh)
  ];

  proof = builtins.deepSeq assertions {
    dawnstarDomain = dawnstarConfig.homelab.core.network.router.domain;
    testDomain = coreCompatConfig.homelab.router.domain;
    testSecretApp = coreCompatConfig.homelab.aiSecrets.requests.test-secret.app;
    testSecretSopsFile = toString coreCompatConfig.homelab.secrets.defaultSopsFile;
    testPrototypeIrFile = toString extensionCompatConfig.homelab.extensionsPrototype.irFile;
    testEdgeAllowSsh = edgeCompatConfig.homelab.edgeFirewall.allowSsh;
  };
in
  pkgs.writeText "namespace-compat-eval.json" (builtins.toJSON proof)
