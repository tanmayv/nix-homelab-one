{
  pkgs,
  extensionsPrototypeModule,
}: let
  python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
  nfcMusicProxyPython = pkgs.python3.withPackages (ps: [ps.aiohttp]);
  actionRunnerPython = pkgs.python3.withPackages (ps: [ps.jsonschema]);
  runtimeCommandJson = builtins.toJSON [
    "/run/current-system/sw/bin/sh"
    "-c"
    "set -e; export LISTEN_HOST=127.0.0.1 LISTEN_PORT=18087 TAGS_FILE=\"$STATE_DIRECTORY/tags.json\" PROXY_TOKEN_FILE=\"$CREDENTIALS_DIRECTORY/proxy-token\" MA_BASE_URL=http://127.0.0.1:18095 HEOS_HOST=127.0.0.1 HEOS_PORT=51255 LOG_LEVEL=INFO; exec /run/current-system/sw/bin/run-nfc-music-proxy-real"
  ];
  authoritativeRoot = pkgs.runCommand "trusted-service-action-nfc-fixtures" {} ''
    mkdir -p $out/extensions/instances $out/packs/nfc-music-proxy $out/ir $out/actions

    cat > $out/extensions/sources.json <<'EOF'
    {
      "apiVersion": "homelab.extensions.sources/v1alpha1",
      "kind": "SourceRegistry",
      "sources": [
        {
          "id": "nfc-music-proxy-pack",
          "type": "git",
          "url": "https://git.mundus.in/tanmay/homelab-pack-nfc-music-proxy.git",
          "defaultBranch": "main",
          "metadataPath": "homelab-pack.json",
          "approvedRevisions": [
            {
              "rev": "0123456789abcdef0123456789abcdef01234567",
              "approvedAt": "2026-05-17T12:00:00Z",
              "approvedBy": "tanmay"
            }
          ]
        }
      ]
    }
    EOF

    cat > $out/extensions/instances/nfc-music-proxy-main.json <<'EOF'
    {
      "apiVersion": "homelab.instance/v1alpha1",
      "kind": "ExtensionInstance",
      "instanceId": "nfc-music-proxy-main",
      "enabled": true,
      "targetHost": "dawnstar",
      "sourceId": "nfc-music-proxy-pack",
      "revision": "0123456789abcdef0123456789abcdef01234567",
      "packId": "nfc-music-proxy",
      "settings": {},
      "logicalSecrets": {
        "proxy-token": "nfc-music-proxy-token"
      },
      "operatorPolicy": {
        "allowPublicExposure": false
      }
    }
    EOF

    cat > $out/packs/nfc-music-proxy/homelab-pack.json <<'EOF'
    {
      "apiVersion": "homelab.pack/v1alpha1",
      "kind": "PackMetadata",
      "packId": "nfc-music-proxy",
      "packVersion": "0.1.0",
      "lane": "generic-app",
      "renderApiVersion": "extension-ir/v1alpha1",
      "settingsSchemaPath": "schemas/settings.schema.json",
      "renderer": {
        "type": "executable",
        "entry": "bin/render"
      },
      "logicalSecrets": [
        {
          "name": "proxy-token",
          "required": true,
          "description": "token for authenticated proxy API calls"
        }
      ]
    }
    EOF

    cat > $out/ir/nfc-music-proxy-main.json <<'EOF'
    {
      "apiVersion": "extension-ir/v1alpha1",
      "kind": "ExtensionIR",
      "instanceId": "nfc-music-proxy-main",
      "services": [
        {
          "name": "app",
          "runtime": {
            "type": "package-command",
            "command": ${runtimeCommandJson}
          },
          "ports": [
            {
              "name": "http",
              "containerPort": 18087,
              "protocol": "tcp"
            }
          ],
          "stateDirs": [
            {
              "logicalName": "data",
              "purpose": "data"
            }
          ],
          "secretRefs": [
            {
              "logicalName": "proxy-token",
              "secretId": "nfc-music-proxy-token"
            }
          ]
        }
      ]
    }
    EOF

    cat > $out/actions/registry.json <<'EOF'
    {
      "apiVersion": "homelab.service-actions/v1alpha1",
      "kind": "ServiceActionRegistry",
      "actions": [
        {
          "id": "media.nfc-music-proxy.list_tags",
          "service": "nfc-music-proxy",
          "instanceId": "nfc-music-proxy-main",
          "description": "List configured NFC tag bindings via the local proxy API.",
          "runner": {
            "type": "control-plane-handler",
            "handler": "nfc-music-proxy",
            "serviceName": "app",
            "portName": "http"
          },
          "requiredSecrets": ["proxy-token"],
          "allowedUpstreamRequests": [
            {
              "method": "GET",
              "path": "/tags"
            }
          ],
          "authScope": "actions:read:nfc-music-proxy",
          "confirmation": "none",
          "auditFields": ["requestId", "actionId", "instanceId", "resultCount"],
          "inputSchema": {
            "type": "object",
            "additionalProperties": false,
            "properties": {}
          },
          "outputSchema": {
            "type": "object",
            "additionalProperties": false,
            "required": ["ok", "actionId", "resultCount", "tags"],
            "properties": {
              "ok": {"type": "boolean"},
              "actionId": {"type": "string"},
              "resultCount": {"type": "integer"},
              "tags": {
                "type": "object",
                "additionalProperties": {"type": "object"}
              }
            }
          }
        },
        {
          "id": "media.nfc-music-proxy.bind_tag",
          "service": "nfc-music-proxy",
          "instanceId": "nfc-music-proxy-main",
          "description": "Bind an NFC tag to a media URI using the local proxy API.",
          "runner": {
            "type": "control-plane-handler",
            "handler": "nfc-music-proxy",
            "serviceName": "app",
            "portName": "http"
          },
          "requiredSecrets": ["proxy-token"],
          "allowedUpstreamRequests": [
            {
              "method": "POST",
              "path": "/tag/{tag_id}"
            }
          ],
          "authScope": "actions:write:nfc-music-proxy",
          "confirmation": "on-write",
          "auditFields": ["requestId", "actionId", "instanceId", "tagId", "uri", "playerId"],
          "inputSchema": {
            "type": "object",
            "additionalProperties": false,
            "required": ["tagId", "type"],
            "properties": {
              "tagId": {"type": "string", "minLength": 1},
              "uri": {"type": "string", "minLength": 1},
              "playerId": {"type": "string"},
              "name": {"type": "string"},
              "type": {"enum": ["artist", "album", "playlist", "track"]}
            },
            "anyOf": [
              {"required": ["uri"]},
              {"required": ["name"]}
            ]
          },
          "outputSchema": {
            "type": "object",
            "additionalProperties": false,
            "required": ["ok", "actionId", "tagId", "status"],
            "properties": {
              "ok": {"type": "boolean"},
              "actionId": {"type": "string"},
              "tagId": {"type": "string"},
              "status": {"enum": ["bound"]}
            }
          }
        }
      ]
    }
    EOF

    ${python}/bin/python ${../scripts/validate-extension-schemas.py} \
      ${../schemas/extensions/source-registry-v1alpha1.schema.json} $out/extensions/sources.json \
      ${../schemas/extensions/instance-v1alpha1.schema.json} $out/extensions/instances/nfc-music-proxy-main.json \
      ${../schemas/extensions/pack-metadata-v1alpha1.schema.json} $out/packs/nfc-music-proxy/homelab-pack.json \
      ${../schemas/extensions/extension-ir-v1alpha1.schema.json} $out/ir/nfc-music-proxy-main.json \
      ${../schemas/actions/service-action-registry-v1alpha1.schema.json} $out/actions/registry.json \
      --dir-schema ${../schemas/extensions/instance-v1alpha1.schema.json} $out/extensions/instances \
      --cross-check $out/extensions/sources.json $out/extensions/instances/nfc-music-proxy-main.json $out/packs/nfc-music-proxy/homelab-pack.json $out/ir/nfc-music-proxy-main.json
  '';
  runRealProxy = pkgs.writeShellScriptBin "run-nfc-music-proxy-real" ''
    exec ${nfcMusicProxyPython}/bin/python3 /etc/nfc-music-proxy/proxy.py
  '';
in
  pkgs.testers.runNixOSTest {
    name = "trusted-service-action-nfc-music-proxy";

    nodes.vm = {lib, ...}: {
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

      networking.hostName = "prototype-vm";
      system.stateVersion = "25.05";
      environment.systemPackages = [pkgs.bash pkgs.curl pkgs.jq runRealProxy];
      environment.etc."nfc-music-proxy/proxy.py".source = ../source-code/nfc-music-proxy/proxy.py;

      system.activationScripts.extensions-prototype-secret-fixture = ''
        mkdir -p /run/secrets
        printf 'proxy-secret-value\n' > /run/secrets/nfc-music-proxy-token
        chmod 0400 /run/secrets/nfc-music-proxy-token
      '';

      homelab.extensionsPrototype = {
        enable = true;
        irFile = authoritativeRoot + "/ir/nfc-music-proxy-main.json";
        instanceId = "nfc-music-proxy-main";
        registryFile = authoritativeRoot + "/extensions/sources.json";
        instancesDir = authoritativeRoot + "/extensions/instances";
        packMetadataFile = authoritativeRoot + "/packs/nfc-music-proxy/homelab-pack.json";
      };
    };

    testScript = ''
      start_all()

      vm.wait_for_unit("multi-user.target")
      vm.wait_for_unit("extension-nfc-music-proxy-main-app.service")
      vm.wait_for_open_port(18087)
      vm.fail("curl --max-time 2 -fsS http://127.0.0.1:18087/tags")

      vm.succeed("""${actionRunnerPython}/bin/python ${../scripts/invoke-service-action.py} --registry ${authoritativeRoot}/actions/registry.json --instance ${authoritativeRoot}/extensions/instances/nfc-music-proxy-main.json --ir ${authoritativeRoot}/ir/nfc-music-proxy-main.json --action-id media.nfc-music-proxy.list_tags --input-json '{}' | tee /tmp/nfc-list-tags-1.json | jq -e '.ok == true and .actionId == "media.nfc-music-proxy.list_tags" and .resultCount == 0 and .tags == {}'""")
      vm.fail("grep -F 'proxy-secret-value' /tmp/nfc-list-tags-1.json")

      vm.succeed("""${actionRunnerPython}/bin/python ${../scripts/invoke-service-action.py} --registry ${authoritativeRoot}/actions/registry.json --instance ${authoritativeRoot}/extensions/instances/nfc-music-proxy-main.json --ir ${authoritativeRoot}/ir/nfc-music-proxy-main.json --action-id media.nfc-music-proxy.bind_tag --input-json '{"tagId":"04-a1-b2-c3","type":"playlist","uri":"library://playlist/123","playerId":"denon-test"}' | tee /tmp/nfc-bind-tag.json | jq -e '.ok == true and .actionId == "media.nfc-music-proxy.bind_tag" and .tagId == "04-a1-b2-c3" and .status == "bound"'""")
      vm.fail("grep -F 'proxy-secret-value' /tmp/nfc-bind-tag.json")

      vm.succeed("""${actionRunnerPython}/bin/python ${../scripts/invoke-service-action.py} --registry ${authoritativeRoot}/actions/registry.json --instance ${authoritativeRoot}/extensions/instances/nfc-music-proxy-main.json --ir ${authoritativeRoot}/ir/nfc-music-proxy-main.json --action-id media.nfc-music-proxy.list_tags --input-json '{}' | tee /tmp/nfc-list-tags-2.json | jq -e '.ok == true and .resultCount == 1 and .tags["04-a1-b2-c3"].type == "playlist" and .tags["04-a1-b2-c3"].player_id == "denon-test"'""")
      vm.succeed("""jq -e '.[\"04-a1-b2-c3\"].uri == \"library://playlist/123\"' /var/lib/extension-nfc-music-proxy-main-app-data/tags.json""")
    '';
  }
