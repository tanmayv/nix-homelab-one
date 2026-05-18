{ lib, ... }: {
  imports = [
    (lib.mkAliasOptionModule ["homelab" "core" "storage" "nas"] ["homelab" "nas"])
    (lib.mkAliasOptionModule ["homelab" "core" "security" "gpgAgent"] ["homelab" "gpgAgent"])
    (lib.mkAliasOptionModule ["homelab" "core" "operatorTools" "neovim"] ["homelab" "neovim"])
  ];
}
