{ pkgs, lib, nixosSystem, coreDomainsModule, servicesModule, serviceRegistryModule, lanHttpsProxyModule, routerModule, firewallModule, netnsModule }:
let
  baseModules = [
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
  ];

  baseConfig = {
    networking.hostName = "services-alias-test";
    system.stateVersion = "26.05";

    homelab.router = {
      enable = true;
      lanAddress = "10.27.0.1/24";
      lanCidr = "10.27.0.0/24";
      upstreamCidr = "192.0.2.0/24";
    };
    homelab.firewall = {
      enable = true;
      vpnCidr = "10.80.0.0/24";
    };

    homelab.core.domains = {
      default = "mundus.in";
      zones = {
        "mundus.in" = {
          provider = "cloudflare";
          account = "primary";
        };
        "brolabs.ai" = {
          provider = "cloudflare";
          account = "brolabs";
        };
      };
    };
  };

  testConfig = (nixosSystem {
    system = pkgs.stdenv.hostPlatform.system;
    modules = baseModules ++ [
      baseConfig
      {
        homelab.services = {
          enable = true;
          integrations.proxy.enable = true;
          integrations.serviceRegistry.enable = true;

          apps."legacy.mundus.in" = {
            access = "public";
            upstream = "http://127.0.0.1:8080";
            websockets = false;
          };

          apps.music = {
            access = "public";
            upstream = "http://127.0.0.1:8095";
            websockets = true;
            hostAliases = [
              { subdomain = "music"; zone = "mundus.in"; }
              { subdomain = "music"; zone = "brolabs.ai"; }
            ];
          };

          apps.mixed = {
            access = "public";
            upstream = "http://127.0.0.1:8096";
            hosts = [
              { name = "mixed.mundus.in"; zone = "mundus.in"; }
              {
                name = "mixed.brolabs.ai";
                zone = "brolabs.ai";
                access = "lan";
                publishLanDns = false;
              }
            ];
          };
        };
      }
    ];
  }).config;

  duplicateConfig = (nixosSystem {
    system = pkgs.stdenv.hostPlatform.system;
    modules = baseModules ++ [
      baseConfig
      {
        homelab.services = {
          enable = true;
          integrations.proxy.enable = false;
          integrations.serviceRegistry.enable = false;
          apps.first = {
            access = "public";
            upstream = "http://127.0.0.1:8101";
            hosts = [ { name = "dupe.mundus.in"; zone = "mundus.in"; } ];
          };
          apps.second = {
            access = "lan";
            upstream = "http://127.0.0.1:8102";
            hosts = [ { name = "dupe.mundus.in"; zone = "mundus.in"; } ];
          };
        };
      }
    ];
  }).config;

  assertEq = name: expected: actual:
    if expected == actual then "" else builtins.throw "${name} mismatch: expected ${builtins.toJSON expected}, got ${builtins.toJSON actual}";
  assertMsg = cond: msg: if cond then "" else builtins.throw msg;
  hasAssertionFailure = messageNeedle: builtins.any (a: (a.assertion == false) && (builtins.match ".*${messageNeedle}.*" a.message != null)) duplicateConfig.assertions;
in
pkgs.runCommand "core-services-alias-publication-eval" {} ''
  ${assertEq "legacy attr-key-as-host preserved" "http://127.0.0.1:8080" testConfig.homelab.core.publish.apps."legacy.mundus.in".upstream}
  ${assertEq "legacy public host present" true (builtins.elem "legacy.mundus.in" testConfig.homelab.core.publish.publicHosts)}
  ${assertEq "music mundus vhost upstream" "http://127.0.0.1:8095" testConfig.homelab.lanHttpsProxy.vhosts."music.mundus.in".upstream}
  ${assertEq "music brolabs vhost upstream" "http://127.0.0.1:8095" testConfig.homelab.lanHttpsProxy.vhosts."music.brolabs.ai".upstream}
  ${assertEq "mixed brolabs access override lowers registry exposure" "lan" testConfig.homelab.serviceRegistry.services."mixed.brolabs.ai".exposure}
  ${assertEq "mixed brolabs publishLanDns override" false testConfig.homelab.serviceRegistry.services."mixed.brolabs.ai".dns.lan.enable}
  ${assertEq "public hosts" ["legacy.mundus.in" "mixed.mundus.in" "music.mundus.in" "music.brolabs.ai"] testConfig.homelab.core.publish.publicHosts}
  ${assertEq "lan hosts" ["mixed.brolabs.ai"] testConfig.homelab.core.publish.lanHosts}
  ${assertEq "mundus public hosts by zone" ["legacy.mundus.in" "mixed.mundus.in" "music.mundus.in"] testConfig.homelab.core.publish.publicHostsByZone."mundus.in"}
  ${assertEq "brolabs public hosts by zone" ["music.brolabs.ai"] testConfig.homelab.core.publish.publicHostsByZone."brolabs.ai"}
  ${assertMsg (hasAssertionFailure "duplicate concrete host") "duplicate concrete host assertion was not generated"}
  touch $out
''
