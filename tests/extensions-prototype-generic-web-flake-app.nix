{
  pkgs,
  extensionsPrototypeModule,
}: let
  appServer = pkgs.runCommand "generic-web-flake-fixture-server" {} ''
    mkdir -p $out/bin
    cp ${pkgs.python3}/bin/python3 $out/bin/generic-web-flake-fixture-server
  '';
  staticSite = pkgs.writeTextDir "index.html" "generic web flake app ok";
  appServerPath = builtins.unsafeDiscardStringContext "${appServer}/bin/generic-web-flake-fixture-server";
  staticSitePath = builtins.unsafeDiscardStringContext "${staticSite}";
  irFile = pkgs.writeText "generic-web-flake-app-ir.json" (builtins.toJSON {
    apiVersion = "extension-ir/v1alpha1";
    kind = "ExtensionIR";
    instanceId = "generic-web-flake-demo";
    services = [
      {
        name = "server";
        runtime = {
          type = "package-command";
          command = [appServerPath "--directory" staticSitePath];
        };
        ports = [{name = "http"; containerPort = 18088; protocol = "tcp";}];
        stateDirs = [{logicalName = "data"; purpose = "application data";}];
        secretRefs = [{logicalName = "session-secret"; secretId = "generic-web-session-secret";}];
      }
    ];
    healthChecks = [{type = "http"; service = "server"; portName = "http"; path = "/"; expect = 200;}];
    publishRequests = [{host = "generic-web-demo.mundus.in"; service = "server"; portName = "http"; access = "lan";}];
    backupItems = [{service = "server"; stateDir = "data"; recoveryNote = "restore app data before starting service";}];
  });

  moduleEval = pkgs.lib.evalModules {
    modules = [
      extensionsPrototypeModule
      ({lib, ...}: {
        options.assertions = lib.mkOption {type = lib.types.listOf lib.types.anything; default = [];};
        options.systemd.services = lib.mkOption {type = lib.types.attrsOf lib.types.anything; default = {};};
        options.homelab.aiSecrets.requests = lib.mkOption {type = lib.types.attrsOf lib.types.anything; default = {};};
        options.homelab.services.enable = lib.mkOption {type = lib.types.bool; default = false;};
        options.homelab.services.integrations.proxy.enable = lib.mkOption {type = lib.types.bool; default = false;};
        options.homelab.services.integrations.serviceRegistry.enable = lib.mkOption {type = lib.types.bool; default = false;};
        options.homelab.services.apps = lib.mkOption {type = lib.types.attrsOf lib.types.anything; default = {};};
        options.homelab.backups.items = lib.mkOption {type = lib.types.attrsOf lib.types.anything; default = {};};
      })
      {homelab.extensionsPrototype = {enable = true; inherit irFile;};}
    ];
  };

  serviceFile = pkgs.writeText "generic-web-flake-service.json" (builtins.toJSON moduleEval.config.systemd.services."extension-generic-web-flake-demo-server");
  requestsFile = pkgs.writeText "generic-web-flake-requests.json" (builtins.toJSON moduleEval.config.homelab.aiSecrets.requests);
  appsFile = pkgs.writeText "generic-web-flake-apps.json" (builtins.toJSON moduleEval.config.homelab.services.apps);
  healthFile = pkgs.writeText "generic-web-flake-health.json" (builtins.toJSON moduleEval.config.homelab.extensionsPrototype.loweredHealthChecks);
  backupFile = pkgs.writeText "generic-web-flake-backups.json" (builtins.toJSON moduleEval.config.homelab.backups.items);
  assertionsFile = pkgs.writeText "generic-web-flake-assertions.json" (builtins.toJSON (builtins.filter (item: !(item.assertion)) moduleEval.config.assertions));
in
pkgs.runCommand "extensions-prototype-generic-web-flake-app" {} ''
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
exec_start = service["serviceConfig"]["ExecStart"]
assert "generic-web-flake-fixture-server" in exec_start, exec_start
assert " /nix/store/" in exec_start or exec_start.startswith("/nix/store/"), exec_start
assert "sh -c" not in exec_start, exec_start
assert "$(`" not in exec_start and ";" not in exec_start, exec_start
assert service["serviceConfig"]["StateDirectory"] == ["extension-generic-web-flake-demo-server-data"], service
assert service["serviceConfig"]["LoadCredential"] == ["session-secret:/run/secrets/generic-web-session-secret"], service
assert service["unitConfig"]["ConditionPathExists"] == ["/run/secrets/generic-web-session-secret"], service

assert requests["generic-web-session-secret"]["requestedBy"] == "generic-web-flake-demo", requests
assert requests["generic-web-session-secret"]["restartUnits"] == ["extension-generic-web-flake-demo-server.service"], requests

assert apps["generic-web-demo.mundus.in"] == {
    "host": "generic-web-demo.mundus.in",
    "access": "lan",
    "upstream": "http://127.0.0.1:18088",
    "websockets": False,
}, apps
assert health == [{
    "type": "http",
    "service": "server",
    "unit": "extension-generic-web-flake-demo-server.service",
    "portName": "http",
    "path": "/",
    "expect": 200,
    "url": "http://127.0.0.1:18088/",
    "port": 18088,
}], health
assert backups["extension-generic-web-flake-demo-server-data"]["paths"] == ["/var/lib/extension-generic-web-flake-demo-server-data"], backups
PY
  touch $out
''
