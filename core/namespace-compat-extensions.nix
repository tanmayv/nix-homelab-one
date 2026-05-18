{lib, ...}: {
  imports = [
    (lib.mkAliasOptionModule ["homelab" "extension" "prototype"] ["homelab" "extensionsPrototype"])
  ];
}
