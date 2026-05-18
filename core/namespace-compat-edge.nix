{lib, ...}: {
  imports = [
    (lib.mkAliasOptionModule ["homelab" "core" "edge" "firewall"] ["homelab" "edgeFirewall"])
    (lib.mkAliasOptionModule ["homelab" "core" "edge" "httpsGateway"] ["homelab" "edgeHttpsGateway"])
  ];
}
