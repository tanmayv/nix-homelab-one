{ lib, ... }: {
  imports = [
    (lib.mkAliasOptionModule ["homelab" "core" "services" "homeAssistant"] ["homelab" "home-assistant"])
    (lib.mkAliasOptionModule ["homelab" "core" "services" "mqtt"] ["homelab" "mqtt"])
    (lib.mkAliasOptionModule ["homelab" "core" "services" "lanDashboard"] ["homelab" "lan-dashboard"])
    (lib.mkAliasOptionModule ["homelab" "core" "storage" "nas"] ["homelab" "nas"])
    (lib.mkAliasOptionModule ["homelab" "core" "security" "gpgAgent"] ["homelab" "gpgAgent"])
    (lib.mkAliasOptionModule ["homelab" "core" "operatorTools" "neovim"] ["homelab" "neovim"])
    (lib.mkAliasOptionModule ["homelab" "core" "fixtures" "helloWorld"] ["homelab" "helloWorld"])
  ];
}
