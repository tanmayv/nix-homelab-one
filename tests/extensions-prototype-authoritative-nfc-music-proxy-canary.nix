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
          instanceId = "nfc-music-proxy-canary";
          registryFile = ../extensions/sources.json;
          instancesDir = ../extensions/instances;
          packMetadataFile = ../extensions/packs/nfc-music-proxy/metadata.json;
          irFile = ../extensions/ir/nfc-music-proxy-canary.json;
        };
      }
    ];
  };

  serviceFile = pkgs.writeText "authoritative-nfc-canary-service.json" (builtins.toJSON moduleEval.config.systemd.services."extension-nfc-music-proxy-canary-app");
  requestsFile = pkgs.writeText "authoritative-nfc-canary-secret-requests.json" (builtins.toJSON moduleEval.config.homelab.aiSecrets.requests);
  appsFile = pkgs.writeText "authoritative-nfc-canary-apps.json" (builtins.toJSON moduleEval.config.homelab.services.apps);
  healthFile = pkgs.writeText "authoritative-nfc-canary-health.json" (builtins.toJSON moduleEval.config.homelab.extensionsPrototype.loweredHealthChecks);
  backupFile = pkgs.writeText "authoritative-nfc-canary-backups.json" (builtins.toJSON moduleEval.config.homelab.backups.items);
  assertionsFile = pkgs.writeText "authoritative-nfc-canary-assertions.json" (builtins.toJSON (builtins.filter (item: !(item.assertion)) moduleEval.config.assertions));
in
  pkgs.runCommand "extensions-prototype-authoritative-nfc-music-proxy-canary" {} ''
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
assert service["unitConfig"]["ConditionPathExists"] == [
    "/run/secrets/nfc-music-proxy-canary-token",
    "/run/secrets/music-assistant-token",
], service
assert service["serviceConfig"]["StateDirectory"] == ["extension-nfc-music-proxy-canary-app-data"], service
assert service["serviceConfig"]["LoadCredential"] == [
    "proxy-token:/run/secrets/nfc-music-proxy-canary-token",
    "music-assistant-token:/run/secrets/music-assistant-token",
], service
assert "run-nfc-music-proxy-real-canary" in service["serviceConfig"]["ExecStart"], service
assert "MA_TOKEN_FILE=\"$CREDENTIALS_DIRECTORY/music-assistant-token\"" in service["serviceConfig"]["ExecStart"], service

assert requests["nfc-music-proxy-canary-token"]["restartUnits"] == ["extension-nfc-music-proxy-canary-app.service"], requests
assert requests["music-assistant-token"]["restartUnits"] == ["extension-nfc-music-proxy-canary-app.service"], requests
assert requests["nfc-music-proxy-canary-token"]["path"] == "/run/secrets/nfc-music-proxy-canary-token", requests
assert requests["music-assistant-token"]["path"] == "/run/secrets/music-assistant-token", requests

assert apps["nfc-player-canary.mundus.in"]["access"] == "lan", apps
assert apps["nfc-player-canary.mundus.in"]["upstream"] == "http://127.0.0.1:18090", apps

assert health == [{
    "type": "http",
    "service": "app",
    "unit": "extension-nfc-music-proxy-canary-app.service",
    "portName": "http",
    "path": "/health",
    "expect": 200,
    "url": "http://127.0.0.1:18090/health",
    "port": 18090,
}], health

assert backups["extension-nfc-music-proxy-canary-app-data"] == {
    "label": "extension nfc-music-proxy-canary app data",
    "paths": ["/var/lib/extension-nfc-music-proxy-canary-app-data"],
    "services": ["extension-nfc-music-proxy-canary-app.service"],
    "recoveryNotes": ["restore tags.json before starting the service so tag-to-media bindings persist"],
}, backups
PY

    touch $out
  ''
