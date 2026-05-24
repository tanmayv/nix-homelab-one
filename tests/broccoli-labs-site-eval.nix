{ pkgs, dawnstarConfig, vpsConfig }:
let
  dawnstarDomains = dawnstarConfig.homelab.core.domains.zones;
  apps = dawnstarConfig.homelab.core.publish.apps;
  publicHosts = dawnstarConfig.homelab.core.publish.publicHosts;
  publicHostsByZone = dawnstarConfig.homelab.core.publish.publicHostsByZone;
  vhosts = dawnstarConfig.homelab.core.ingress.lanProxy.vhosts;
  certs = dawnstarConfig.security.acme.certs;
  localSite = dawnstarConfig.services.nginx.virtualHosts."broccoli-labs-zero-local";
  sharedCloudflareEnv = toString dawnstarConfig.homelab.core.secrets.materialization.cloudflare.credentialsFile;
  vpsDdnsDomains = vpsConfig.services.cloudflare-ddns.domains;

  assertEq = name: expected: actual:
    if expected == actual then "" else builtins.throw "${name} mismatch: expected ${builtins.toJSON expected}, got ${builtins.toJSON actual}";
  assertMsg = cond: msg: if cond then "" else builtins.throw msg;
  contains = needle: haystack: builtins.match ".*${needle}.*" haystack != null;
in
pkgs.runCommand "broccoli-labs-site-eval" {} ''
  ${assertEq "brolabs zone provider" "cloudflare" dawnstarDomains."brolabs.ai".provider}
  ${assertEq "brolabs zone DNS env uses shared Cloudflare env" sharedCloudflareEnv (toString dawnstarDomains."brolabs.ai".credentialsFile)}
  ${assertEq "brolabs zone ACME env uses shared Cloudflare env" sharedCloudflareEnv (toString dawnstarDomains."brolabs.ai".acmeCredentialsFile)}
  ${assertEq "brolabs vps record disabled" false dawnstarDomains."brolabs.ai".vpsRecord.enable}

  ${assertEq "www app upstream" "http://127.0.0.1:18123" apps."www.brolabs.ai".upstream}
  ${assertEq "www app access" "public" apps."www.brolabs.ai".access}
  ${assertEq "www app websockets" false apps."www.brolabs.ai".websockets}
  ${assertEq "apex app upstream" "http://127.0.0.1:18123" apps."brolabs.ai".upstream}
  ${assertEq "apex app access" "public" apps."brolabs.ai".access}
  ${assertMsg (contains "return 301 https://www.brolabs.ai" vhosts."brolabs.ai".extraNginxConfig) "apex vhost must redirect to www.brolabs.ai"}

  ${assertMsg (builtins.elem "www.brolabs.ai" publicHosts) "www.brolabs.ai missing from publicHosts"}
  ${assertMsg (builtins.elem "brolabs.ai" publicHosts) "brolabs.ai missing from publicHosts"}
  ${assertMsg (builtins.elem "www.brolabs.ai" publicHostsByZone."brolabs.ai") "www.brolabs.ai missing from brolabs publicHostsByZone"}
  ${assertMsg (builtins.elem "brolabs.ai" publicHostsByZone."brolabs.ai") "brolabs.ai missing from brolabs publicHostsByZone"}

  ${assertEq "www cert env" sharedCloudflareEnv (toString certs."www.brolabs.ai".environmentFile)}
  ${assertEq "apex cert env" sharedCloudflareEnv (toString certs."brolabs.ai".environmentFile)}
  ${assertEq "local site listen address" "127.0.0.1" (builtins.elemAt localSite.listen 0).addr}
  ${assertEq "local site listen port" 18123 (builtins.elemAt localSite.listen 0).port}

  ${assertMsg (builtins.elem "www.brolabs.ai" vpsDdnsDomains) "VPS Cloudflare DDNS must include www.brolabs.ai"}
  ${assertMsg (builtins.elem "brolabs.ai" vpsDdnsDomains) "VPS Cloudflare DDNS must include brolabs.ai"}
  ${assertMsg (builtins.elem "vps.mundus.in" vpsDdnsDomains) "VPS Cloudflare DDNS must retain vps.mundus.in"}
  touch $out
''
