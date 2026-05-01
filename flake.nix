{
  description = "N150 homelab NixOS flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixPiAgent.url = "github:rbright/nix-pi-agent";
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    niri-flake = {
      url = "github:sodiboo/niri-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    self,
    nixpkgs,
    nixPiAgent,
    sops-nix,
    niri-flake,
    home-manager,
    ...
  }: let
    system = "x86_64-linux";
    lib = nixpkgs.lib;
  in {
    nixosModules = {
      home-manager = home-manager.nixosModules.home-manager;
      niri = niri-flake.nixosModules.niri;
      sops = sops-nix.nixosModules.sops;
      homelab-router = import ./modules/homelab/router;
      homelab-firewall = import ./modules/homelab/firewall;
      homelab-netns = import ./modules/homelab/netns;
      homelab-mqtt = import ./modules/homelab/mqtt;
      homelab-lan-dashboard = import ./modules/homelab/lan-dashboard;
      homelab-lan-https-proxy = import ./modules/homelab/lan-https-proxy;
      homelab-gpg-agent = import ./modules/homelab/gpg-agent;
      homelab-secrets = import ./modules/homelab/secrets;
      homelab-edge-firewall = import ./modules/homelab/edge-firewall;
      homelab-wireguard = import ./modules/homelab/wireguard;
      homelab-home-assistant = import ./modules/homelab/home-assistant;
      homelab-databases = import ./modules/homelab/databases;
      homelab-neovim = import ./modules/homelab/neovim;
      homelab-nas = import ./modules/homelab/nas;
      homelab-edge-https-gateway = import ./modules/homelab/edge-https-gateway;
      homelab-service-registry = import ./modules/homelab/service-registry;
      homelab-hello-world = import ./modules/homelab/hello-world;
      homelab-services = import ./modules/homelab/services;
    };

    nixosConfigurations.dawnstar = lib.nixosSystem {
      inherit system;
      specialArgs = {
        inherit niri-flake;
        inherit nixPiAgent;
      };
      modules =
        [
          {nixpkgs.overlays = [niri-flake.overlays.niri];}
          self.nixosModules.niri
          self.nixosModules.home-manager
          self.nixosModules.sops
          ./hosts/dawnstar
          self.nixosModules.homelab-router
          self.nixosModules.homelab-firewall
          self.nixosModules.homelab-netns
          self.nixosModules.homelab-mqtt
          self.nixosModules.homelab-lan-dashboard
          self.nixosModules.homelab-lan-https-proxy
          self.nixosModules.homelab-gpg-agent
          self.nixosModules.homelab-secrets
          self.nixosModules.homelab-wireguard
          self.nixosModules.homelab-home-assistant
          self.nixosModules.homelab-databases
          self.nixosModules.homelab-neovim
          self.nixosModules.homelab-nas
          self.nixosModules.homelab-service-registry
          self.nixosModules.homelab-hello-world
          self.nixosModules.homelab-services
        ]
        ++ lib.optional (builtins.pathExists ./hosts/dawnstar/hardware-configuration.nix)
        ./hosts/dawnstar/hardware-configuration.nix;
    };

    nixosConfigurations.vps = lib.nixosSystem {
      inherit system;
      modules =
        [
          self.nixosModules.sops
          ./hosts/vps
          self.nixosModules.homelab-edge-firewall
          self.nixosModules.homelab-secrets
          self.nixosModules.homelab-wireguard
          self.nixosModules.homelab-edge-https-gateway
        ]
        ++ lib.optional (builtins.pathExists ./hosts/vps/hardware-configuration.nix)
        ./hosts/vps/hardware-configuration.nix;
    };

    formatter.${system} = nixpkgs.legacyPackages.${system}.alejandra;
  };
}
