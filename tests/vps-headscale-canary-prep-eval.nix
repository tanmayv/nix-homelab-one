{
  pkgs,
  lib,
  nixosConfig,
}: let
  cfg = nixosConfig.homelab.headscale;
  vhost = nixosConfig.services.nginx.virtualHosts.${cfg.publicHost};
  listenPorts = map (entry: entry.port) vhost.listen;
  firewallTcp = nixosConfig.homelab.edgeFirewall.extraAllowedTcpPorts;
  ddnsDomains = nixosConfig.services.cloudflare-ddns.domains;

  assertMsg = lib.asserts.assertMsg;
  assertEq = name: expected: actual:
    assertMsg (expected == actual) "${name}: expected ${builtins.toJSON expected}, got ${builtins.toJSON actual}";
  assertContains = name: needle: haystack:
    assertMsg (builtins.elem needle haystack) "${name}: missing ${builtins.toJSON needle}";

  assertions = [
    (assertEq "headscale enabled on vps" true cfg.enable)
    (assertEq "headscale publication mode" "dedicated-tls-port" cfg.publication.mode)
    (assertEq "headscale dedicated TLS port" 8443 cfg.publication.dedicatedTlsPort)
    (assertEq "headscale server URL includes port" "https://headscale.mundus.in:8443" cfg.serverUrl)
    (assertEq "headscale DNS nameservers set" ["1.1.1.1" "9.9.9.9"] nixosConfig.services.headscale.settings.dns.nameservers.global)
    (assertEq "headscale listens on loopback" "127.0.0.1" cfg.listenAddress)
    (assertEq "raw headscale firewall remains closed" false cfg.openFirewall)
    (assertEq "dawnstar tailscale client not enabled in this slice" false cfg.client.enable)
    (assertEq "wireguard remains enabled" true nixosConfig.homelab.wireguard.enable)
    (assertEq "wireguard port unchanged" 51820 nixosConfig.homelab.wireguard.listenPort)
    (assertEq "edge 80/443 upstream unchanged" "10.80.0.2" nixosConfig.homelab.edgeHttpsGateway.upstreamHost)
    (assertContains "vps firewall opens only dedicated Headscale TLS port via extra TCP" 8443 firewallTcp)
    (assertContains "nginx vhost listens on dedicated TLS port" 8443 listenPorts)
    (assertEq "nginx headscale vhost ACME enabled" true vhost.enableACME)
    (assertEq "nginx headscale vhost only SSL" true vhost.onlySSL)
    (assertEq "nginx headscale proxy loopback" "http://127.0.0.1:8085" vhost.locations."/".proxyPass)
    (assertEq "Headscale ACME cert uses Cloudflare DNS" "cloudflare" nixosConfig.security.acme.certs.${cfg.publicHost}.dnsProvider)
    (assertContains "Cloudflare DDNS includes headscale host" cfg.publicHost ddnsDomains)
  ];

  proof = builtins.deepSeq assertions {
    publicHost = cfg.publicHost;
    serverUrl = cfg.serverUrl;
    listenPorts = listenPorts;
    firewallTcp = firewallTcp;
    edgeUpstream = nixosConfig.homelab.edgeHttpsGateway.upstreamHost;
    wireguardPort = nixosConfig.homelab.wireguard.listenPort;
  };
in
  pkgs.writeText "vps-headscale-canary-prep-eval.json" (builtins.toJSON proof)
