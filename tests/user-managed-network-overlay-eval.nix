{ pkgs, lib, userManagedInterfaceModule }:
let
  stubModule = { lib, ... }: {
    options = {
      networking.hostName = lib.mkOption {
        type = lib.types.str;
      };

      users.users = lib.mkOption {
        type = lib.types.attrsOf (lib.types.submodule ({ ... }: {
          options.openssh.authorizedKeys.keys = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [];
          };
        }));
        default = {};
      };

      homelab.core.network.router.domain = lib.mkOption {
        type = lib.types.str;
        default = "default.test";
      };

      homelab.core.network.router.dns.upstreamServers = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ "8.8.8.8" ];
      };

      homelab.core.ingress.lanProxy.acme.email = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
      };

      homelab.core.serviceRegistry.cloudflare.zone = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
      };

      homelab.core.serviceRegistry.cloudflare.address = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
      };

      homelab.core.serviceRegistry.cloudflare.publicProxied = lib.mkOption {
        type = lib.types.bool;
        default = true;
      };

      homelab.core.secrets.requests = lib.mkOption {
        type = lib.types.attrsOf lib.types.anything;
        default = {};
      };
    };
  };

  evalHost = hostConfig:
    lib.evalModules {
      modules = [
        userManagedInterfaceModule
        stubModule
        {
          networking.hostName = "overlay-test-host";
          homelab.userManaged.overlay-test-host = hostConfig;
        }
      ];
    };

  legacyConfig = (evalHost {
    domain = "legacy.example.test";
    ssh.root.authorizedKeys = [ "ssh-ed25519 AAAAlegacy root@test" ];
  }).config;

  canonicalConfig = (evalHost {
    domain = "legacy.example.test";
    network = {
      domain.base = "canonical.example.test";
      acme.email = "ops@example.test";
      dns.upstreamServers = [ "1.1.1.1" "9.9.9.9" ];
      cloudflare = {
        zone = "example.test";
        publicDnsAddress = "203.0.113.10";
        publicProxied = false;
      };
      cloudflared = {
        enable = true;
        tunnelName = "demo-tunnel";
        tokenSecretRequest = true;
      };
    };
    ssh.tanmay.authorizedKeys = [ "ssh-ed25519 AAAAcanonical tanmay@test" ];
  }).config;

  nullConfig = (evalHost {
    network = {
      domain.base = null;
      acme.email = null;
      dns.upstreamServers = null;
      cloudflare = {
        zone = null;
        publicDnsAddress = null;
        publicProxied = null;
      };
      cloudflared = {
        enable = true;
        tunnelName = "reserved-only";
        tokenSecretRequest = true;
      };
    };
  }).config;

  assertEq = name: expected: actual:
    lib.asserts.assertMsg (expected == actual) "${name} mismatch";

  assertJsonEq = name: expected: actual:
    lib.asserts.assertMsg (builtins.toJSON expected == builtins.toJSON actual) "${name} mismatch";

  assertions = [
    (assertEq "legacy domain lowers to router domain" "legacy.example.test" legacyConfig.homelab.core.network.router.domain)
    (assertJsonEq "legacy root ssh keys preserved" [ "ssh-ed25519 AAAAlegacy root@test" ] legacyConfig.users.users.root.openssh.authorizedKeys.keys)
    (assertEq "network domain takes precedence" "canonical.example.test" canonicalConfig.homelab.core.network.router.domain)
    (assertEq "acme email lowers" "ops@example.test" canonicalConfig.homelab.core.ingress.lanProxy.acme.email)
    (assertJsonEq "dns upstream lowers" [ "1.1.1.1" "9.9.9.9" ] canonicalConfig.homelab.core.network.router.dns.upstreamServers)
    (assertEq "cloudflare zone lowers" "example.test" canonicalConfig.homelab.core.serviceRegistry.cloudflare.zone)
    (assertEq "cloudflare address lowers" "203.0.113.10" canonicalConfig.homelab.core.serviceRegistry.cloudflare.address)
    (assertEq "cloudflare proxied lowers" false canonicalConfig.homelab.core.serviceRegistry.cloudflare.publicProxied)
    (assertJsonEq "canonical tanmay ssh keys preserved" [ "ssh-ed25519 AAAAcanonical tanmay@test" ] canonicalConfig.users.users.tanmay.openssh.authorizedKeys.keys)
    (assertJsonEq "reserved cloudflared fields do not create secret requests" {} canonicalConfig.homelab.core.secrets.requests)
    (assertEq "null domain leaves default router domain" "default.test" nullConfig.homelab.core.network.router.domain)
    (assertJsonEq "null dns leaves default upstream servers" [ "8.8.8.8" ] nullConfig.homelab.core.network.router.dns.upstreamServers)
    (assertEq "null acme email leaves default" null nullConfig.homelab.core.ingress.lanProxy.acme.email)
    (assertEq "null cloudflare zone leaves default" null nullConfig.homelab.core.serviceRegistry.cloudflare.zone)
    (assertEq "null cloudflare address leaves default" null nullConfig.homelab.core.serviceRegistry.cloudflare.address)
    (assertEq "null cloudflare proxied leaves default" true nullConfig.homelab.core.serviceRegistry.cloudflare.publicProxied)
    (assertJsonEq "null config creates no secret requests" {} nullConfig.homelab.core.secrets.requests)
  ];

  proof = builtins.deepSeq assertions {
    legacyDomain = legacyConfig.homelab.core.network.router.domain;
    canonicalDomain = canonicalConfig.homelab.core.network.router.domain;
    acmeEmail = canonicalConfig.homelab.core.ingress.lanProxy.acme.email;
    dnsUpstreams = canonicalConfig.homelab.core.network.router.dns.upstreamServers;
    cloudflare = {
      zone = canonicalConfig.homelab.core.serviceRegistry.cloudflare.zone;
      address = canonicalConfig.homelab.core.serviceRegistry.cloudflare.address;
      publicProxied = canonicalConfig.homelab.core.serviceRegistry.cloudflare.publicProxied;
    };
    secretRequests = canonicalConfig.homelab.core.secrets.requests;
    nullDefaults = {
      domain = nullConfig.homelab.core.network.router.domain;
      dnsUpstreams = nullConfig.homelab.core.network.router.dns.upstreamServers;
      acmeEmail = nullConfig.homelab.core.ingress.lanProxy.acme.email;
      cloudflare = {
        zone = nullConfig.homelab.core.serviceRegistry.cloudflare.zone;
        address = nullConfig.homelab.core.serviceRegistry.cloudflare.address;
        publicProxied = nullConfig.homelab.core.serviceRegistry.cloudflare.publicProxied;
      };
    };
  };
in
pkgs.writeText "user-managed-network-overlay-eval.json" (builtins.toJSON proof)
