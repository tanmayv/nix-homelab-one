{ pkgs, lib, nixosSystem, compatCoreServicesModule, compatCoreServicesHostLocalModule, compatCoreDataModule, sopsModule, homelabModules }:
let
  minimalConfig = (nixosSystem {
    system = pkgs.stdenv.hostPlatform.system;
    modules = [
      sopsModule
      compatCoreServicesModule
      compatCoreServicesHostLocalModule
      compatCoreDataModule
      homelabModules.router
      homelabModules.netns
      homelabModules.firewall
      homelabModules.secrets
      homelabModules.lan-https-proxy
      homelabModules.services
      homelabModules.service-registry
      homelabModules.backups
      homelabModules.home-assistant
      homelabModules.mqtt
      homelabModules.lan-dashboard
      homelabModules.databases
      homelabModules.nas
      homelabModules.gpg-agent
      homelabModules.neovim
      homelabModules.hello-world
      {
        networking.hostName = "core-services-compat-test";

        homelab.router.enable = true;
        homelab.router.lanAddress = "10.27.0.1/24";
        homelab.router.upstreamAddress = "192.168.0.200/24";
        homelab.router.upstreamGateway = "192.168.0.1";
        homelab.router.upstreamInterface = "eth0";
        homelab.router.lanInterfaces = [ "eth1" ];
        homelab.router.dns.enable = true;

        homelab.core.services.homeAssistant.enable = true;
        homelab.core.services.homeAssistant.publish.enable = true;
        homelab.core.services.homeAssistant.publish.host = "ha.example.test";

        homelab.core.services.mqtt.enable = true;
        homelab.core.services.mqtt.port = 19999;

        homelab.core.services.lanDashboard.enable = true;
        homelab.core.services.lanDashboard.port = 18088;
        homelab.core.services.lanDashboard.publish.enable = true;
        homelab.core.services.lanDashboard.publish.host = "dashboard.example.test";

        homelab.core.data.databases.postgresql.enable = true;
        homelab.core.data.databases.postgresql.databases = [ { name = "hass"; owner = "hass"; } ];
        homelab.core.data.databases.postgresql.roles = [ { name = "hass"; } ];

        homelab.core.storage.nas.enable = true;
        homelab.core.storage.nas.shares.media.remote = "nas.example:/volume/media";

        homelab.core.security.gpgAgent.enable = true;
        homelab.core.operatorTools.neovim.enable = true;

        homelab.core.fixtures.helloWorld.enable = true;
        homelab.core.fixtures.helloWorld.publish.enable = true;
        homelab.core.fixtures.helloWorld.publish.host = "hello.example.test";
      }
    ];
  }).config;

  assertEq = name: expected: actual:
    lib.asserts.assertMsg (expected == actual) "${name} mismatch";

  assertJsonEq = name: expected: actual:
    lib.asserts.assertMsg (builtins.toJSON expected == builtins.toJSON actual) "${name} mismatch";

  assertions = [
    (assertEq "homeAssistant enable" true minimalConfig.homelab.home-assistant.enable)
    (assertEq "homeAssistant publish host" "ha.example.test" minimalConfig.homelab.home-assistant.publish.host)
    (assertEq "mqtt enable" true minimalConfig.homelab.mqtt.enable)
    (assertEq "mqtt port" 19999 minimalConfig.homelab.mqtt.port)
    (assertEq "lanDashboard enable" true minimalConfig.homelab.lan-dashboard.enable)
    (assertEq "lanDashboard port" 18088 minimalConfig.homelab.lan-dashboard.port)
    (assertEq "lanDashboard publish host" "dashboard.example.test" minimalConfig.homelab.lan-dashboard.publish.host)
    (assertEq "databases postgresql enable" true minimalConfig.homelab.databases.postgresql.enable)
    (assertJsonEq "databases roles" [ { name = "hass"; } ] minimalConfig.homelab.databases.postgresql.roles)
    (assertEq "nas share remote" "nas.example:/volume/media" minimalConfig.homelab.nas.shares.media.remote)
    (assertEq "gpgAgent enable" true minimalConfig.homelab.gpgAgent.enable)
    (assertEq "neovim enable" true minimalConfig.homelab.neovim.enable)
    (assertEq "helloWorld enable" true minimalConfig.homelab.helloWorld.enable)
    (assertEq "helloWorld publish host" "hello.example.test" minimalConfig.homelab.helloWorld.publish.host)
  ];

  proof = builtins.deepSeq assertions {
    homeAssistantHost = minimalConfig.homelab.home-assistant.publish.host;
    mqttPort = minimalConfig.homelab.mqtt.port;
    lanDashboardHost = minimalConfig.homelab.lan-dashboard.publish.host;
    databaseName = (builtins.head minimalConfig.homelab.databases.postgresql.databases).name;
    nasRemote = minimalConfig.homelab.nas.shares.media.remote;
    gpgAgentEnabled = minimalConfig.homelab.gpgAgent.enable;
    neovimEnabled = minimalConfig.homelab.neovim.enable;
    helloWorldHost = minimalConfig.homelab.helloWorld.publish.host;
  };
in
  pkgs.writeText "core-services-namespace-compat-eval.json" (builtins.toJSON proof)
