{ lib, ... }: {
  imports = [
    (lib.mkAliasOptionModule ["homelab" "core" "services" "homeAssistant"] ["homelab" "home-assistant"])
    (lib.mkAliasOptionModule ["homelab" "core" "services" "authelia"] ["homelab" "authelia"])
    (lib.mkAliasOptionModule ["homelab" "core" "services" "mqtt"] ["homelab" "mqtt"])
    (lib.mkAliasOptionModule ["homelab" "core" "services" "lanDashboard"] ["homelab" "lan-dashboard"])
    (lib.mkAliasOptionModule ["homelab" "core" "fixtures" "helloWorld"] ["homelab" "helloWorld"])
  ];
}
