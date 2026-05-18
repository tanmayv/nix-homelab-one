{lib, ...}: {
  imports = [
    (lib.mkAliasOptionModule ["homelab" "core" "deployd"] ["homelab" "deployd"])
  ];
}
