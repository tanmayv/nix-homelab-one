{
  home-manager-core,
  home-manager-extensions,
  inputs,
  ...
}: {
  home-manager.useGlobalPkgs = true;
  home-manager.useUserPackages = true;
  home-manager.backupFileExtension = "hm-bak";
  home-manager.extraSpecialArgs = {
    inherit home-manager-core home-manager-extensions inputs;
    userSettings = import ./home-settings.nix;
  };

  home-manager.users.tanmay = import ./home.nix;
}
