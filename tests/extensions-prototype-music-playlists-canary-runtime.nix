{
  pkgs,
  extensionsPrototypeModule,
}: let
  runMusicPlaylistsCanary = pkgs.writeShellScriptBin "run-music-playlists-canary" ''
    exec ${pkgs.python3}/bin/python3 ${../source-code/music-playlists-canary/server.py} "$@"
  '';
in
  pkgs.testers.runNixOSTest {
    name = "extensions-prototype-music-playlists-canary-runtime";

    nodes.vm = {
      lib,
      ...
    }: {
      imports = [
        extensionsPrototypeModule
        {
          options.homelab.aiSecrets.requests = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
          options.homelab.services.enable = lib.mkOption {
            type = lib.types.bool;
            default = false;
          };
          options.homelab.services.integrations.proxy.enable = lib.mkOption {
            type = lib.types.bool;
            default = false;
          };
          options.homelab.services.integrations.serviceRegistry.enable = lib.mkOption {
            type = lib.types.bool;
            default = false;
          };
          options.homelab.services.apps = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
          options.homelab.backups.items = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
        }
      ];

      networking.hostName = "music-playlists-canary-vm";
      system.stateVersion = "25.05";
      environment.systemPackages = [pkgs.curl pkgs.jq runMusicPlaylistsCanary];

      system.activationScripts.music-playlists-canary-fixtures = ''
        mkdir -p /mnt/nas/media/Music
      '';

      homelab.extensionsPrototype = {
        enable = true;
        instanceId = "music-playlists-canary";
        registryFile = ../extensions/sources.json;
        instancesDir = ../extensions/instances;
        packMetadataFile = ../extensions/packs/music-playlists/metadata.json;
        irFile = ../extensions/ir/music-playlists-canary.json;
      };
    };

    testScript = ''
      start_all()
      vm.wait_for_unit("extension-music-playlists-canary-app.service")
      vm.wait_for_open_port(18110)
      vm.succeed("curl -fsS http://127.0.0.1:18110/healthz | jq -e '.ok == true and .mode == \"metadata-only\" and .mediaRoot == \"/mnt/nas/media/Music\" and .playlistOutputDir == \"/mnt/nas/media/Music\" and (.stateDir | contains(\"/var/lib/extension-music-playlists-canary-app-data\"))'")
    '';
  }
