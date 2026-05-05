# homelab-services

Reusable NixOS modules for the homelab stack.

## Scope

This flake contains the routing and service-layer modules used by hosts like `dawnstar` and `vps`.

It is intentionally limited to:
- router/network modules
- reverse proxy and DNS publishing modules
- service catalog/registry modules
- homelab service wrappers like Home Assistant, MQTT, databases, NAS, etc.

It does **not** own:
- host-specific machine definitions
- deployment daemons
- orchestration/control-plane logic
- dashboard or multi-tenant management concerns

Those should live in a separate appliance/control-plane layer.

## Exports

`nixosModules` exports:
- `router`
- `firewall`
- `netns`
- `mqtt`
- `lan-dashboard`
- `lan-https-proxy`
- `gpg-agent`
- `secrets`
- `edge-firewall`
- `wireguard`
- `home-assistant`
- `databases`
- `neovim`
- `nas`
- `edge-https-gateway`
- `service-registry`
- `hello-world`
- `services`
- `default` (imports all of the above)

## Consuming from another flake

Example:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    homelab-services.url = "path:../homelab-services";
    homelab-services.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { nixpkgs, homelab-services, ... }: let
    system = "x86_64-linux";
    lib = nixpkgs.lib;
    homelabModules = homelab-services.nixosModules;
  in {
    nixosConfigurations.example = lib.nixosSystem {
      inherit system;
      modules = [
        ./hosts/example
        homelabModules.router
        homelabModules.firewall
        homelabModules.lan-https-proxy
        homelabModules.service-registry
        homelabModules.services
      ];
    };
  };
}
```

## In this repository

The root `flake.nix` consumes this library flake and uses its exported modules for:
- `nixosConfigurations.dawnstar`
- `nixosConfigurations.vps`
