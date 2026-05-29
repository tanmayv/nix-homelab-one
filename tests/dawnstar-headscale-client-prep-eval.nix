{
  pkgs,
  lib,
  nixosConfig,
}: let
  cfg = nixosConfig.homelab.headscale;
  deploydConfig = builtins.fromJSON (builtins.unsafeDiscardStringContext nixosConfig.environment.etc."homelab-deployd/config.json".text);
  rules = nixosConfig.networking.nftables.ruleset;
  dnsRecords = nixosConfig.homelab.router.dns.aRecords;

  assertMsg = lib.asserts.assertMsg;
  assertEq = name: expected: actual:
    assertMsg (expected == actual) "${name}: expected ${builtins.toJSON expected}, got ${builtins.toJSON actual}";
  assertContains = name: needle: haystack:
    assertMsg (lib.strings.hasInfix needle haystack) "${name}: missing ${needle}";
  assertElem = name: needle: haystack:
    assertMsg (builtins.elem needle haystack) "${name}: missing ${builtins.toJSON needle}";

  assertions = [
    (assertEq "dawnstar does not run headscale server" false cfg.enable)
    (assertEq "dawnstar tailscale client enabled" true cfg.client.enable)
    (assertEq "dawnstar headscale server url" "https://headscale.mundus.in:8443" cfg.serverUrl)
    (assertElem "dawnstar local DNS includes headscale canary" {
        name = "headscale.mundus.in";
        address = "66.116.207.238";
      }
      dnsRecords)
    (assertEq "dawnstar tailscale auth key path" "/run/secrets/headscale-dawnstar-preauth-key" nixosConfig.services.tailscale.authKeyFile)
    (assertEq "dawnstar tailscale login server flag" ["--login-server=https://headscale.mundus.in:8443"] nixosConfig.services.tailscale.extraUpFlags)
    (assertEq "wireguard remains enabled" true nixosConfig.homelab.wireguard.enable)
    (assertEq "wireguard peer endpoint unchanged" "66.116.207.238:51820" (builtins.head nixosConfig.homelab.wireguard.peers).endpoint)
    (assertEq "dual vpn cidrs" ["10.80.0.0/24" "100.64.0.0/10"] nixosConfig.homelab.firewall.vpnCidrs)
    (assertEq "dual vpn interfaces" ["wg0" "tailscale0"] nixosConfig.homelab.firewall.vpnInterfaces)
    (assertContains "firewall includes tailnet cidr" "100.64.0.0/10" rules)
    (assertContains "firewall includes tailscale interface" ''"tailscale0"'' rules)
    (assertEq "deployd vpn profile units" ["wg-quick-wg0.service" "tailscaled.service"] deploydConfig.health.requiredServices.vpn)
  ];

  proof = builtins.deepSeq assertions {
    serverUrl = cfg.serverUrl;
    authKeyFile = nixosConfig.services.tailscale.authKeyFile;
    vpnCidrs = nixosConfig.homelab.firewall.vpnCidrs;
    vpnInterfaces = nixosConfig.homelab.firewall.vpnInterfaces;
    dnsRecords = dnsRecords;
    deploydVpnUnits = deploydConfig.health.requiredServices.vpn;
  };
in
  pkgs.writeText "dawnstar-headscale-client-prep-eval.json" (builtins.toJSON proof)
