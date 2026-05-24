{ pkgs, lib, nixosSystem, dawnstarConfig, coreDomainsModule, lanHttpsProxyModule, routerModule, firewallModule, netnsModule }:
let
  testConfig = (nixosSystem {
    system = pkgs.stdenv.hostPlatform.system;
    modules = [
      coreDomainsModule
      lanHttpsProxyModule
      routerModule
      firewallModule
      netnsModule
      {
        networking.hostName = "core-acme-per-zone-test";
        system.stateVersion = "26.05";

        homelab.router = {
          enable = true;
          lanAddress = "10.27.0.1/24";
          lanCidr = "10.27.0.0/24";
          upstreamCidr = "192.0.2.0/24";
        };
        homelab.firewall.enable = true;

        homelab.core.domains = {
          default = "mundus.in";
          zones = {
            "mundus.in" = {
              provider = "cloudflare";
              account = "primary";
              acmeCredentialsFile = "/run/secrets/cloudflare-mundus-dns-token";
            };
            "brolabs.ai" = {
              provider = "cloudflare";
              account = "brolabs";
              acmeCredentialsFile = "/run/secrets/cloudflare-brolabs-dns-token";
            };
          };
        };

        homelab.lanHttpsProxy = {
          enable = true;
          acme = {
            enable = true;
            email = "ops@example.test";
            environmentFile = "/run/secrets/cloudflare-global-fallback-token";
          };
          openFirewall = {
            lan = false;
            upstream = false;
            vpn = false;
          };
          vhosts = {
            "music.mundus.in".upstream = "http://127.0.0.1:8095";
            "music.brolabs.ai".upstream = "http://127.0.0.1:8096";
            "fallback.example.net".upstream = "http://127.0.0.1:8097";
          };
        };
      }
    ];
  }).config;

  certs = testConfig.security.acme.certs;
  vhosts = testConfig.homelab.lanHttpsProxy.vhosts;
  dawnstarCerts = dawnstarConfig.security.acme.certs or {};

  assertEq = name: expected: actual:
    if expected == actual then "" else builtins.throw "${name} mismatch: expected ${builtins.toJSON expected}, got ${builtins.toJSON actual}";
  assertMsg = cond: msg: if cond then "" else builtins.throw msg;
in
pkgs.runCommand "core-acme-per-zone-eval" {} ''
  ${assertEq "mundus cert env" "/run/secrets/cloudflare-mundus-dns-token" (toString certs."music.mundus.in".environmentFile)}
  ${assertEq "brolabs cert env" "/run/secrets/cloudflare-brolabs-dns-token" (toString certs."music.brolabs.ai".environmentFile)}
  ${assertEq "fallback cert env" "/run/secrets/cloudflare-global-fallback-token" (toString certs."fallback.example.net".environmentFile)}
  ${assertEq "mundus vhost derived env" "/run/secrets/cloudflare-mundus-dns-token" (toString vhosts."music.mundus.in".acme.environmentFile)}
  ${assertEq "brolabs vhost derived env" "/run/secrets/cloudflare-brolabs-dns-token" (toString vhosts."music.brolabs.ai".acme.environmentFile)}
  ${assertEq "global dns provider preserved" "cloudflare" certs."music.mundus.in".dnsProvider}
  ${assertMsg (!(builtins.hasAttr "music.brolabs.ai" dawnstarCerts)) "phase 3 must not add a real brolabs cert to dawnstar"}
  touch $out
''
