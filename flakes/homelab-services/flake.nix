{
  description = "Reusable homelab NixOS modules for routing and services";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = {nixpkgs, ...}: let
    modules = {
      router = import ./modules/homelab/router;
      firewall = import ./modules/homelab/firewall;
      netns = import ./modules/homelab/netns;
      mqtt = import ./modules/homelab/mqtt;
      lan-dashboard = import ./modules/homelab/lan-dashboard;
      lan-https-proxy = import ./modules/homelab/lan-https-proxy;
      gpg-agent = import ./modules/homelab/gpg-agent;
      secrets = import ./modules/homelab/secrets;
      edge-firewall = import ./modules/homelab/edge-firewall;
      wireguard = import ./modules/homelab/wireguard;
      headscale = import ./modules/homelab/headscale;
      home-assistant = import ./modules/homelab/home-assistant;
      authelia = import ./modules/homelab/authelia;
      databases = import ./modules/homelab/databases;
      backups = import ./modules/homelab/backups;
      neovim = import ./modules/homelab/neovim;
      nas = import ./modules/homelab/nas;
      edge-https-gateway = import ./modules/homelab/edge-https-gateway;
      service-registry = import ./modules/homelab/service-registry;
      hello-world = import ./modules/homelab/hello-world;
      services = import ./modules/homelab/services;
      extensions-prototype = import ./modules/homelab/extensions-prototype;
    };
  in {
    nixosModules =
      modules
      // {
        default = {
          imports = builtins.attrValues modules;
        };
      };
  };
}
