{
  pkgs,
  extensionsPrototypeModule,
}: let
  moduleEval = pkgs.lib.evalModules {
    modules = [
      extensionsPrototypeModule
      ({lib, ...}: {
        options.assertions = lib.mkOption {
          type = lib.types.listOf lib.types.anything;
          default = [];
        };
        options.systemd.services = lib.mkOption {
          type = lib.types.attrsOf lib.types.anything;
          default = {};
        };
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
      })
      {
        homelab.extensionsPrototype = {
          enable = true;
          instanceId = "music-playlists-canary";
          registryFile = ../extensions/sources.json;
          instancesDir = ../extensions/instances;
          packMetadataFile = ../extensions/packs/music-playlists/metadata.json;
          irFile = ../extensions/ir/music-playlists-canary.json;
        };
      }
    ];
  };

  serviceFile = pkgs.writeText "authoritative-music-playlists-canary-service.json" (builtins.toJSON moduleEval.config.systemd.services."extension-music-playlists-canary-app");
  requestsFile = pkgs.writeText "authoritative-music-playlists-canary-secret-requests.json" (builtins.toJSON moduleEval.config.homelab.aiSecrets.requests);
  appsFile = pkgs.writeText "authoritative-music-playlists-canary-apps.json" (builtins.toJSON moduleEval.config.homelab.services.apps);
  healthFile = pkgs.writeText "authoritative-music-playlists-canary-health.json" (builtins.toJSON moduleEval.config.homelab.extensionsPrototype.loweredHealthChecks);
  backupFile = pkgs.writeText "authoritative-music-playlists-canary-backups.json" (builtins.toJSON moduleEval.config.homelab.backups.items);
  assertionsFile = pkgs.writeText "authoritative-music-playlists-canary-assertions.json" (builtins.toJSON (builtins.filter (item: !(item.assertion)) moduleEval.config.assertions));
in
  pkgs.runCommand "extensions-prototype-authoritative-music-playlists-canary" {} ''
    ${pkgs.python3}/bin/python3 - <<'PY'
import json
from pathlib import Path

service = json.loads(Path('${serviceFile}').read_text())
requests = json.loads(Path('${requestsFile}').read_text())
apps = json.loads(Path('${appsFile}').read_text())
health = json.loads(Path('${healthFile}').read_text())
backups = json.loads(Path('${backupFile}').read_text())
failed_assertions = json.loads(Path('${assertionsFile}').read_text())

assert failed_assertions == [], failed_assertions
assert service["wantedBy"] == ["multi-user.target"], service
assert service.get("unitConfig", {}) == {}, service
assert service["serviceConfig"]["StateDirectory"] == ["extension-music-playlists-canary-app-data"], service
assert service["serviceConfig"]["LoadCredential"] == [], service
assert "PLAYLIST_LISTEN_HOST=127.0.0.1" in service["serviceConfig"]["ExecStart"], service
assert "PLAYLIST_LISTEN_PORT=18110" in service["serviceConfig"]["ExecStart"], service
assert "MUSIC_LIBRARY_ROOT=/mnt/nas/media/Music" in service["serviceConfig"]["ExecStart"], service
assert "PLAYLIST_OUTPUT_DIR=/mnt/nas/media/Music" in service["serviceConfig"]["ExecStart"], service
assert "PLAYLIST_CANARY_MODE=metadata-only" in service["serviceConfig"]["ExecStart"], service
assert 'PLAYLIST_STATE_DIR="$STATE_DIRECTORY"' in service["serviceConfig"]["ExecStart"], service
assert "/run/current-system/sw/bin/run-music-playlists-canary" in service["serviceConfig"]["ExecStart"], service

assert requests == {}, requests

assert apps["music-playlists-canary.mundus.in"]["access"] == "lan", apps
assert apps["music-playlists-canary.mundus.in"]["upstream"] == "http://127.0.0.1:18110", apps

assert health == [{
    "type": "http",
    "service": "app",
    "unit": "extension-music-playlists-canary-app.service",
    "portName": "http",
    "path": "/healthz",
    "expect": 200,
    "url": "http://127.0.0.1:18110/healthz",
    "port": 18110,
}], health

assert backups["extension-music-playlists-canary-app-data"] == {
    "label": "extension music-playlists-canary app data",
    "paths": ["/var/lib/extension-music-playlists-canary-app-data"],
    "services": ["extension-music-playlists-canary-app.service"],
    "recoveryNotes": ["restore helper canary state before starting the service if prior playlist test metadata should be preserved"],
}, backups
PY

    touch $out
  ''
