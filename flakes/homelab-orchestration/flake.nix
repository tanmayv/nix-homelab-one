{
  description = "Host-local orchestration modules and tools for managed NixOS appliances";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = {nixpkgs, self, ...}: let
    systems = ["x86_64-linux"];
    forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    pyLibPath = toString ./bin;
  in {
    packages = forAllSystems (pkgs: {
      deployd = pkgs.writeShellApplication {
        name = "homelab-deployd";
        runtimeInputs = [pkgs.python3 pkgs.nix pkgs.nixos-rebuild pkgs.systemd pkgs.coreutils pkgs.jq];
        text = ''export PYTHONPATH=${pyLibPath}:''${PYTHONPATH:-}
exec ${pkgs.python3}/bin/python ${./bin/deployd.py} "$@"'';
      };

      healthcheck = pkgs.writeShellApplication {
        name = "homelab-healthcheck";
        runtimeInputs = [pkgs.python3 pkgs.systemd pkgs.iproute2 pkgs.coreutils pkgs.nettools];
        text = ''export PYTHONPATH=${pyLibPath}:''${PYTHONPATH:-}
exec ${pkgs.python3}/bin/python ${./bin/healthcheck.py} "$@"'';
      };

      rollback-helper = pkgs.writeShellApplication {
        name = "homelab-rollback-helper";
        runtimeInputs = [pkgs.python3 pkgs.systemd pkgs.coreutils];
        text = ''export PYTHONPATH=${pyLibPath}:''${PYTHONPATH:-}
exec ${pkgs.python3}/bin/python ${./bin/rollback-helper.py} "$@"'';
      };
    });

    nixosModules = {
      deployd = import ./modules/deployd {
        inherit self;
      };
    };
  };
}
