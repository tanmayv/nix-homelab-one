{
  description = "Host-local orchestration modules and tools for managed NixOS appliances";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = {nixpkgs, self, ...}: let
    systems = ["x86_64-linux"];
    forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
  in {
    packages = forAllSystems (pkgs: let
      pyLib = pkgs.runCommandNoCC "homelab-orchestration-pylib" {} ''
        mkdir -p $out
        cp ${./bin/common.py} $out/common.py
        cp ${./bin/deployd.py} $out/deployd.py
        cp ${./bin/healthcheck.py} $out/healthcheck.py
        cp ${./bin/rollback-helper.py} $out/rollback-helper.py
      '';
    in {
      deployd = pkgs.writeShellApplication {
        name = "homelab-deployd";
        runtimeInputs = [pkgs.python3 pkgs.nix pkgs.nixos-rebuild pkgs.systemd pkgs.coreutils pkgs.jq];
        text = ''export PYTHONPATH=${pyLib}:''${PYTHONPATH:-}
exec ${pkgs.python3}/bin/python ${pyLib}/deployd.py "$@"'';
      };

      healthcheck = pkgs.writeShellApplication {
        name = "homelab-healthcheck";
        runtimeInputs = [pkgs.python3 pkgs.systemd pkgs.iproute2 pkgs.coreutils pkgs.nettools];
        text = ''export PYTHONPATH=${pyLib}:''${PYTHONPATH:-}
exec ${pkgs.python3}/bin/python ${pyLib}/healthcheck.py "$@"'';
      };

      rollback-helper = pkgs.writeShellApplication {
        name = "homelab-rollback-helper";
        runtimeInputs = [pkgs.python3 pkgs.systemd pkgs.coreutils];
        text = ''export PYTHONPATH=${pyLib}:''${PYTHONPATH:-}
exec ${pkgs.python3}/bin/python ${pyLib}/rollback-helper.py "$@"'';
      };
    });

    nixosModules = {
      deployd = import ./modules/deployd {
        inherit self;
      };
    };
  };
}
