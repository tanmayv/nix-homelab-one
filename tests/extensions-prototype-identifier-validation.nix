{
  pkgs,
  extensionsPrototypeModule,
}: let
  python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
  invalidIr = pkgs.writeText "invalid-secret-identifiers-ir.json" (builtins.toJSON {
    apiVersion = "extension-ir/v1alpha1";
    kind = "ExtensionIR";
    instanceId = "bad-secret-test";
    services = [
      {
        name = "app";
        runtime = {
          type = "package-command";
          command = ["/run/current-system/sw/bin/true"];
        };
        secretRefs = [
          {
            logicalName = "app/env";
            secretId = "bad:secret";
          }
        ];
      }
    ];
  });
  invalidInstance = pkgs.writeText "invalid-secret-identifiers-instance.json" (builtins.toJSON {
    apiVersion = "homelab.instance/v1alpha1";
    kind = "ExtensionInstance";
    instanceId = "bad-secret-test";
    enabled = true;
    targetHost = "dawnstar";
    sourceId = "wellness-pack";
    revision = "0123456789abcdef0123456789abcdef01234567";
    packId = "wellness";
    settings = {};
    logicalSecrets = {
      "app/env" = "bad/secret";
    };
  });
  invalidPack = pkgs.writeText "invalid-secret-identifiers-pack.json" (builtins.toJSON {
    apiVersion = "homelab.pack/v1alpha1";
    kind = "PackMetadata";
    packId = "wellness";
    packVersion = "0.1.0";
    lane = "generic-app";
    renderApiVersion = "extension-ir/v1alpha1";
    settingsSchemaPath = "schemas/settings.schema.json";
    renderer = {
      type = "executable";
      entry = "bin/render";
    };
    logicalSecrets = [
      {
        name = "bad/name";
        required = true;
      }
    ];
  });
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
          irFile = invalidIr;
        };
      }
    ];
  };
  failedAssertionMessages = map (item: item.message) (builtins.filter (item: !(item.assertion)) moduleEval.config.assertions);
  failedAssertionMessagesFile = pkgs.writeText "extensions-prototype-invalid-secret-assertions.json" (builtins.toJSON failedAssertionMessages);
in
  pkgs.runCommand "extensions-prototype-identifier-validation" {} ''
    set -euo pipefail

    ! ${python}/bin/python ${../scripts/validate-extension-schemas.py} \
      ${../schemas/extensions/extension-ir-v1alpha1.schema.json} ${invalidIr} \
      > /tmp/invalid-ir.out 2> /tmp/invalid-ir.err
    grep -F 'secretRefs.0.logicalName' /tmp/invalid-ir.err
    grep -F 'secretRefs.0.secretId' /tmp/invalid-ir.err

    ! ${python}/bin/python ${../scripts/validate-extension-schemas.py} \
      ${../schemas/extensions/instance-v1alpha1.schema.json} ${invalidInstance} \
      > /tmp/invalid-instance.out 2> /tmp/invalid-instance.err
    grep -F 'logicalSecrets' /tmp/invalid-instance.err

    ! ${python}/bin/python ${../scripts/validate-extension-schemas.py} \
      ${../schemas/extensions/pack-metadata-v1alpha1.schema.json} ${invalidPack} \
      > /tmp/invalid-pack.out 2> /tmp/invalid-pack.err
    grep -F 'logicalSecrets.0.name' /tmp/invalid-pack.err

    ${pkgs.python3}/bin/python3 - <<'PY'
import json
from pathlib import Path
messages = json.loads(Path('${failedAssertionMessagesFile}').read_text())
assert any('secretRefs.logicalName values must use safe credential identifiers' in msg for msg in messages), messages
assert any('resolved secret names must use safe /run/secrets path identifiers' in msg for msg in messages), messages
PY

    touch $out
  ''
