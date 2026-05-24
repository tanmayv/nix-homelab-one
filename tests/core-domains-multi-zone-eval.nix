{ pkgs, lib, nixosSystem, dawnstarConfig, coreDomainsModule, servicesModule, serviceRegistryModule, lanHttpsProxyModule, routerModule, firewallModule, netnsModule }:
let
  testConfig = (nixosSystem {
    system = pkgs.stdenv.hostPlatform.system;
    modules = [
      ({lib, ...}: {
        imports = [
          (lib.mkAliasOptionModule ["homelab" "core" "publish"] ["homelab" "services"])
        ];
      })
      coreDomainsModule
      servicesModule
      serviceRegistryModule
      lanHttpsProxyModule
      routerModule
      firewallModule
      netnsModule
      {
        networking.hostName = "core-domains-test";

        homelab.serviceRegistry.cloudflare = {
          zone = "mundus.in";
          address = "203.0.113.10";
          publicProxied = true;
          environmentFile = "/run/secrets/cloudflare-mundus-dns-token";
          vpsRecord = {
            enable = true;
            name = "vps.mundus.in";
            proxied = false;
          };
        };

        homelab.core.domains.zones."brolabs.ai" = {
          provider = "cloudflare";
          account = "brolabs";
          publicDnsAddress = "203.0.113.10";
          publicProxied = true;
          credentialsFile = "/run/secrets/cloudflare-brolabs-dns-token";
          acmeCredentialsFile = "/run/secrets/cloudflare-brolabs-dns-token";
        };

        homelab.services = {
          enable = true;
          integrations.proxy.enable = false;
          integrations.serviceRegistry.enable = false;
          apps."auth.mundus.in" = {
            access = "public";
            upstream = "http://127.0.0.1:9093";
          };
          apps."music.brolabs.ai" = {
            access = "public";
            upstream = "http://127.0.0.1:8095";
          };
          apps."lan-only.mundus.in" = {
            access = "lan";
            upstream = "http://127.0.0.1:18080";
          };
        };
      }
    ];
  }).config;

  zones = testConfig.homelab.core.domains.zones;
  byZone = testConfig.homelab.core.publish.publicHostsByZone;
  dawnstarZones = dawnstarConfig.homelab.core.domains.zones;
  dawnstarByZone = dawnstarConfig.homelab.core.publish.publicHostsByZone;

  assertEq = name: expected: actual:
    lib.asserts.assertMsg (expected == actual) "${name} mismatch: expected ${builtins.toJSON expected}, got ${builtins.toJSON actual}";

  assertions = [
    (assertEq "default domain" "mundus.in" testConfig.homelab.core.domains.default)
    (assertEq "legacy mundus provider" "cloudflare" zones."mundus.in".provider)
    (assertEq "legacy mundus publicDnsAddress" "203.0.113.10" zones."mundus.in".publicDnsAddress)
    (assertEq "legacy mundus credentialsFile" "/run/secrets/cloudflare-mundus-dns-token" (toString zones."mundus.in".credentialsFile))
    (assertEq "legacy mundus acmeCredentialsFile" "/run/secrets/cloudflare-mundus-dns-token" (toString zones."mundus.in".acmeCredentialsFile))
    (assertEq "legacy mundus vps record" "vps.mundus.in" zones."mundus.in".vpsRecord.name)
    (assertEq "brolabs account label" "brolabs" zones."brolabs.ai".account)
    (assertEq "brolabs vps record defaults disabled" false zones."brolabs.ai".vpsRecord.enable)
    (assertEq "mundus vps record remains enabled" true zones."mundus.in".vpsRecord.enable)
    (assertEq "public hosts preserved" ["auth.mundus.in" "music.brolabs.ai"] testConfig.homelab.core.publish.publicHosts)
    (assertEq "mundus public hosts by zone" ["auth.mundus.in"] byZone."mundus.in")
    (assertEq "brolabs public hosts by zone" ["music.brolabs.ai"] byZone."brolabs.ai")
    (assertEq "dawnstar default domain" "mundus.in" dawnstarConfig.homelab.core.domains.default)
    (assertEq "dawnstar mundus publicDnsAddress backwards compatible" dawnstarConfig.homelab.core.serviceRegistry.cloudflare.address dawnstarZones."mundus.in".publicDnsAddress)
    (assertEq "dawnstar public hosts by zone preserves mundus list" dawnstarConfig.homelab.core.publish.publicHosts dawnstarByZone."mundus.in")
  ];

  proof = builtins.deepSeq assertions {
    default = testConfig.homelab.core.domains.default;
    zones = builtins.attrNames zones;
    publicHosts = testConfig.homelab.core.publish.publicHosts;
    publicHostsByZone = byZone;
    dawnstarPublicHostsByZone = dawnstarByZone;
  };
in
  pkgs.writeText "core-domains-multi-zone-eval.json" (builtins.toJSON proof)
