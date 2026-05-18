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
          instanceId = "agent-registry-canary";
          registryFile = ../extensions/sources.json;
          instancesDir = ../extensions/instances;
          packMetadataFile = ../extensions/packs/agent-registry/metadata.json;
          irFile = ../extensions/ir/agent-registry-canary.json;
        };
      }
    ];
  };

  serviceFile = pkgs.writeText "authoritative-agent-registry-canary-service.json" (builtins.toJSON moduleEval.config.systemd.services."extension-agent-registry-canary-app");
  requestsFile = pkgs.writeText "authoritative-agent-registry-canary-secret-requests.json" (builtins.toJSON moduleEval.config.homelab.aiSecrets.requests);
  appsFile = pkgs.writeText "authoritative-agent-registry-canary-apps.json" (builtins.toJSON moduleEval.config.homelab.services.apps);
  healthFile = pkgs.writeText "authoritative-agent-registry-canary-health.json" (builtins.toJSON moduleEval.config.homelab.extensionsPrototype.loweredHealthChecks);
  backupFile = pkgs.writeText "authoritative-agent-registry-canary-backups.json" (builtins.toJSON moduleEval.config.homelab.backups.items);
  assertionsFile = pkgs.writeText "authoritative-agent-registry-canary-assertions.json" (builtins.toJSON (builtins.filter (item: !(item.assertion)) moduleEval.config.assertions));
in
  pkgs.runCommand "extensions-prototype-authoritative-agent-registry-canary" {} ''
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
assert service["serviceConfig"]["StateDirectory"] == ["extension-agent-registry-canary-app-data"], service
assert service["serviceConfig"]["LoadCredential"] == [], service
assert "run-agent-registry-canary" in service["serviceConfig"]["ExecStart"], service
assert "AGENT_REGISTRY_AUTH=false" in service["serviceConfig"]["ExecStart"], service
assert "AGENT_REGISTRY_PORT=18091" in service["serviceConfig"]["ExecStart"], service
assert 'AGENT_REGISTRY_STATE_PATH="$STATE_DIRECTORY/state.json"' in service["serviceConfig"]["ExecStart"], service

assert requests == {}, requests

assert apps["agent-registry-canary.mundus.in"]["access"] == "lan", apps
assert apps["agent-registry-canary.mundus.in"]["upstream"] == "http://127.0.0.1:18091", apps

assert health == [{
    "type": "http",
    "service": "app",
    "unit": "extension-agent-registry-canary-app.service",
    "portName": "http",
    "path": "/healthz",
    "expect": 200,
    "url": "http://127.0.0.1:18091/healthz",
    "port": 18091,
}], health

assert backups["extension-agent-registry-canary-app-data"] == {
    "label": "extension agent-registry-canary app data",
    "paths": ["/var/lib/extension-agent-registry-canary-app-data"],
    "services": ["extension-agent-registry-canary-app.service"],
    "recoveryNotes": ["restore state.json before starting the service so queued deliveries and tracker metadata persist"],
}, backups
PY

    touch $out
  ''
