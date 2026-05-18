{
  pkgs,
  extensionsPrototypeModule,
  secretsInterfaceModule,
}: let
  moduleEval = pkgs.lib.evalModules {
    modules = [
      extensionsPrototypeModule
      secretsInterfaceModule
      ({lib, ...}: {
        options.assertions = lib.mkOption {
          type = lib.types.listOf lib.types.anything;
          default = [];
        };
        options.systemd.services = lib.mkOption {
          type = lib.types.attrsOf lib.types.anything;
          default = {};
        };
        options.sops.secrets = lib.mkOption {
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
        homelab.aiSecrets.requests.nfc-music-proxy-canary-token = {
          app = "nfc-music-proxy";
          key = "proxy_token";
          owner = "root";
          group = "root";
          mode = "0400";
          path = "/run/secrets/nfc-music-proxy-canary-token";
          restartUnits = [];
          description = "canary runtime alias for the existing nfc proxy token";
        };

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

  requestsFile = pkgs.writeText "nfc-canary-secret-bootstrap-requests.json" (builtins.toJSON moduleEval.config.homelab.aiSecrets.requests);
  inventoryFile = pkgs.writeText "nfc-canary-secret-bootstrap-inventory.json" (builtins.toJSON moduleEval.config.homelab.aiSecrets.inventory);
in
  pkgs.runCommand "extensions-prototype-nfc-canary-secret-bootstrap" {} ''
    ${pkgs.python3}/bin/python3 - <<'PY'
import json
from pathlib import Path

requests = json.loads(Path('${requestsFile}').read_text())
inventory = json.loads(Path('${inventoryFile}').read_text())

req = requests["nfc-music-proxy-canary-token"]
assert req["app"] == "nfc-music-proxy", req
assert req["key"] == "proxy_token", req
assert req["path"] == "/run/secrets/nfc-music-proxy-canary-token", req
assert req["owner"] == "root", req
assert req["group"] == "root", req
assert req["description"] == "canary runtime alias for the existing nfc proxy token", req
assert req["requestedBy"] == "nfc-music-proxy-canary", req
assert req["restartUnits"] == ["extension-nfc-music-proxy-canary-app.service"], req

ma_req = requests["music-assistant-token"]
assert ma_req["app"] == "extension-nfc-music-proxy-canary", ma_req
assert ma_req["key"] == "music-assistant-token", ma_req
assert ma_req["path"] == "/run/secrets/music-assistant-token", ma_req
assert ma_req["restartUnits"] == ["extension-nfc-music-proxy-canary-app.service"], ma_req

inv = inventory["nfc-music-proxy-canary-token"]
assert inv["key"] == "proxy_token", inv
assert inv["path"] == "/run/secrets/nfc-music-proxy-canary-token", inv
assert inv["requestedBy"] == "nfc-music-proxy-canary", inv
PY

    touch $out
  ''
