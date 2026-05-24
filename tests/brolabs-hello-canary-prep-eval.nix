{ pkgs, lib, nixosSystem, dawnstarConfig, vpsConfig, sopsModule, coreDomainsModule, cloudflareDnsSyncModule, servicesModule, serviceRegistryModule, lanHttpsProxyModule, routerModule, firewallModule, netnsModule, helloWorldModule, secretsModule, secretsInterfaceModule }:
let
  secretRequests = (import ../homelab/ai-secrets.nix).requests;

  testConfig = (nixosSystem {
    system = pkgs.stdenv.hostPlatform.system;
    modules = [
      ({lib, ...}: {
        imports = [
          (lib.mkAliasOptionModule ["homelab" "core" "publish"] ["homelab" "services"])
          (lib.mkAliasOptionModule ["homelab" "core" "serviceRegistry"] ["homelab" "serviceRegistry"])
          (lib.mkAliasOptionModule ["homelab" "core" "ingress" "lanProxy"] ["homelab" "lanHttpsProxy"])
          (lib.mkAliasOptionModule ["homelab" "core" "network" "router"] ["homelab" "router"])
          (lib.mkAliasOptionModule ["homelab" "core" "network" "firewall"] ["homelab" "firewall"])
          (lib.mkAliasOptionModule ["homelab" "core" "fixtures" "helloWorld"] ["homelab" "helloWorld"])
        ];
      })
      sopsModule
      secretsModule
      secretsInterfaceModule
      coreDomainsModule
      cloudflareDnsSyncModule
      servicesModule
      serviceRegistryModule
      lanHttpsProxyModule
      routerModule
      firewallModule
      netnsModule
      helloWorldModule
      ({config, ...}: let
        sharedCloudflareEnvPath = config.homelab.secrets.cloudflare.credentialsFile;
      in {
        networking.hostName = "brolabs-hello-canary-prep-test";
        system.stateVersion = "26.05";

        homelab.aiSecrets.requests = secretRequests;
        homelab.secrets = {
          enable = true;
          defaultSopsFile = ../secrets/trusted/cloudflare.yaml;
          cloudflare.enable = true;
        };

        homelab.core.network.router = {
          enable = true;
          lanAddress = "10.27.0.1/24";
          lanCidr = "10.27.0.0/24";
          upstreamCidr = "192.0.2.0/24";
        };
        homelab.core.network.firewall.enable = true;

        homelab.core.domains = {
          default = "mundus.in";
          zones = {
            "mundus.in" = {
              provider = "cloudflare";
              account = "primary";
              publicDnsAddress = "203.0.113.10";
              publicProxied = true;
              credentialsFile = sharedCloudflareEnvPath;
              acmeCredentialsFile = sharedCloudflareEnvPath;
            };
            "brolabs.ai" = {
              provider = "cloudflare";
              account = "brolabs";
              publicDnsAddress = "203.0.113.10";
              publicProxied = true;
              credentialsFile = sharedCloudflareEnvPath;
              acmeCredentialsFile = sharedCloudflareEnvPath;
              vpsRecord.enable = false;
            };
          };
          cloudflareDnsSync.enable = true;
        };

        homelab.core.ingress.lanProxy.acme = {
          enable = true;
          email = "ops@example.test";
          environmentFile = sharedCloudflareEnvPath;
        };

        homelab.core.fixtures.helloWorld = {
          enable = true;
          port = 18080;
          publish = {
            enable = true;
            host = "hello.brolabs.ai";
            access = "public";
          };
        };
      })
    ];
  }).config;

  sharedCloudflareEnvPath = toString testConfig.homelab.secrets.cloudflare.credentialsFile;
  zone = testConfig.homelab.core.domains.zones."brolabs.ai";
  app = testConfig.homelab.core.publish.apps."hello.brolabs.ai";
  vhost = testConfig.homelab.core.ingress.lanProxy.vhosts."hello.brolabs.ai";
  registry = testConfig.homelab.core.serviceRegistry.services."hello.brolabs.ai";
  cert = testConfig.security.acme.certs."hello.brolabs.ai";
  sync = testConfig.homelab.core.domains.cloudflareDnsSync;
  hasRecord = zoneName: name: builtins.any (record: record.name == name) sync.recordsByZone.${zoneName};
  dawnstarApps = dawnstarConfig.homelab.core.publish.apps or {};
  dawnstarVhosts = dawnstarConfig.homelab.core.ingress.lanProxy.vhosts or {};
  dawnstarCerts = dawnstarConfig.security.acme.certs or {};

  assertEq = name: expected: actual:
    if expected == actual then "" else builtins.throw "${name} mismatch: expected ${builtins.toJSON expected}, got ${builtins.toJSON actual}";
  assertMsg = cond: msg: if cond then "" else builtins.throw msg;
in
pkgs.runCommand "brolabs-hello-canary-prep-eval" {} ''
  ${assertMsg (!(builtins.hasAttr "cloudflare-brolabs-dns-env" secretRequests)) "brolabs must reuse existing cloudflare env secret; no new ai secret request expected"}
  ${assertMsg (!(builtins.hasAttr "cloudflare-brolabs-dns-env" testConfig.homelab.aiSecrets.inventory)) "brolabs secret inventory entry should not exist"}
  ${assertEq "shared cloudflare env path matches rendered sops template" (toString testConfig.sops.templates.cloudflare-dns-env.path) sharedCloudflareEnvPath}
  ${assertEq "brolabs zone DNS env reuses shared cloudflare env" sharedCloudflareEnvPath (toString zone.credentialsFile)}
  ${assertEq "brolabs zone ACME env reuses shared cloudflare env" sharedCloudflareEnvPath (toString zone.acmeCredentialsFile)}
  ${assertEq "brolabs vps record disabled" false zone.vpsRecord.enable}
  ${assertEq "hello app upstream" "http://127.0.0.1:18080" app.upstream}
  ${assertEq "hello app public" "public" app.access}
  ${assertEq "hello app websockets" false app.websockets}
  ${assertEq "hello vhost upstream" "http://127.0.0.1:18080" vhost.upstream}
  ${assertEq "hello registry exposure" "public" registry.exposure}
  ${assertMsg (builtins.elem "hello.brolabs.ai" testConfig.homelab.core.publish.publicHosts) "hello.brolabs.ai missing from publicHosts"}
  ${assertEq "hello publicHostsByZone" ["hello.brolabs.ai"] testConfig.homelab.core.publish.publicHostsByZone."brolabs.ai"}
  ${assertEq "hello ACME env" sharedCloudflareEnvPath (toString cert.environmentFile)}
  ${assertMsg (hasRecord "brolabs.ai" "hello.brolabs.ai") "hello.brolabs.ai DNS sync record missing"}
  ${assertMsg (!(hasRecord "brolabs.ai" "vps.brolabs.ai")) "vps.brolabs.ai must not be generated"}
  ${assertMsg (!(builtins.hasAttr "hello.brolabs.ai" dawnstarApps)) "dawnstar must not have real hello.brolabs.ai app"}
  ${assertMsg (!(builtins.hasAttr "hello.brolabs.ai" dawnstarVhosts)) "dawnstar must not have real hello.brolabs.ai vhost"}
  ${assertMsg (!(builtins.hasAttr "hello.brolabs.ai" dawnstarCerts)) "dawnstar must not have real hello.brolabs.ai cert"}
  ${assertMsg vpsConfig.services.cloudflare-ddns.enable "legacy VPS cloudflare-ddns must remain enabled"}
  touch $out
''
