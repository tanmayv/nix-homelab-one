{ lib, ... }: {
  imports = [
    (lib.mkAliasOptionModule ["homelab" "core" "data" "databases"] ["homelab" "databases"])
  ];
}
