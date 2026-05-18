{
  pkgs,
  extensionsPrototypeModule,
  secretsInterfaceModule,
}: let
  python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
  shellPath = builtins.unsafeDiscardStringContext "${pkgs.bash}/bin/sh";
  authoritativeRoot = pkgs.runCommand "wellness-secret-request-fixtures" {} ''
    mkdir -p $out/extensions/instances $out/packs/wellness $out/ir

    cat > $out/extensions/sources.json <<'EOF'
    {
      "apiVersion": "homelab.extensions.sources/v1alpha1",
      "kind": "SourceRegistry",
      "sources": [
        {
          "id": "wellness-pack",
          "type": "git",
          "url": "https://git.mundus.in/tanmay/homelab-pack-wellness.git",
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

    cat > $out/extensions/instances/wellness-main.json <<'EOF'
    {
      "apiVersion": "homelab.instance/v1alpha1",
      "kind": "ExtensionInstance",
      "instanceId": "wellness-main",
      "enabled": true,
      "targetHost": "dawnstar",
      "sourceId": "wellness-pack",
      "revision": "0123456789abcdef0123456789abcdef01234567",
      "packId": "wellness",
      "settings": {},
      "logicalSecrets": {
        "app-env": "wellness-app-env"
      },
      "operatorPolicy": {
        "allowPublicExposure": false
      }
    }
    EOF

    cat > $out/packs/wellness/homelab-pack.json <<'EOF'
    {
      "apiVersion": "homelab.pack/v1alpha1",
      "kind": "PackMetadata",
      "packId": "wellness",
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
          "name": "app-env",
          "required": true,
          "description": "runtime environment blob"
        }
      ]
    }
    EOF

    cat > $out/ir/wellness-main.json <<EOF
    {
      "apiVersion": "extension-ir/v1alpha1",
      "kind": "ExtensionIR",
      "instanceId": "wellness-main",
      "services": [
        {
          "name": "app",
          "runtime": {
            "type": "package-command",
            "command": [
              "${shellPath}",
              "-c",
              "sleep infinity"
            ]
          },
          "secretRefs": [
            {
              "logicalName": "app-env",
              "secretId": "wellness-app-env"
            }
          ]
        }
      ]
    }
    EOF

    ${python}/bin/python ${../scripts/validate-extension-schemas.py} \
      ${../schemas/extensions/source-registry-v1alpha1.schema.json} $out/extensions/sources.json \
      ${../schemas/extensions/instance-v1alpha1.schema.json} $out/extensions/instances/wellness-main.json \
      ${../schemas/extensions/pack-metadata-v1alpha1.schema.json} $out/packs/wellness/homelab-pack.json \
      ${../schemas/extensions/extension-ir-v1alpha1.schema.json} $out/ir/wellness-main.json \
      --dir-schema ${../schemas/extensions/instance-v1alpha1.schema.json} $out/extensions/instances \
      --cross-check $out/extensions/sources.json $out/extensions/instances/wellness-main.json $out/packs/wellness/homelab-pack.json $out/ir/wellness-main.json
  '';
in
  pkgs.testers.runNixOSTest {
    name = "extensions-prototype-secret-requests";

    nodes.vm = {
      lib,
      config,
      ...
    }: {
      imports = [
        extensionsPrototypeModule
        secretsInterfaceModule
        {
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

          config.environment.etc."extensions-secret-debug.json".text = builtins.toJSON {
            requests = config.homelab.aiSecrets.requests;
            pending = config.homelab.aiSecrets.pending;
            inventory = config.homelab.aiSecrets.inventory;
            sopsSecrets = config.sops.secrets;
          };
        }
      ];

      networking.hostName = "prototype-vm";
      system.stateVersion = "25.05";
      environment.systemPackages = [pkgs.jq];
      system.activationScripts.extensions-prototype-secret-fixture = ''
        mkdir -p /run/secrets
        printf 'metadata-only-secret\n' > /run/secrets/wellness-app-env
        chmod 0400 /run/secrets/wellness-app-env
      '';

      homelab.extensionsPrototype = {
        enable = true;
        irFile = authoritativeRoot + "/ir/wellness-main.json";
        instanceId = "wellness-main";
        registryFile = authoritativeRoot + "/extensions/sources.json";
        instancesDir = authoritativeRoot + "/extensions/instances";
        packMetadataFile = authoritativeRoot + "/packs/wellness/homelab-pack.json";
      };
    };

    testScript = ''
      start_all()

      vm.wait_for_unit("multi-user.target")
      vm.succeed("jq -e '.requests[\"wellness-app-env\"].app == \"extension-wellness-main\" and .requests[\"wellness-app-env\"].requestedBy == \"wellness-main\" and .requests[\"wellness-app-env\"].description == \"runtime environment blob\"' /etc/extensions-secret-debug.json")
      vm.succeed("jq -e '.requests[\"wellness-app-env\"].restartUnits == [\"extension-wellness-main-app.service\"] and .requests[\"wellness-app-env\"].path == \"/run/secrets/wellness-app-env\"' /etc/extensions-secret-debug.json")
      vm.succeed("jq -e '.pending == [\"wellness-app-env\"] and .inventory[\"wellness-app-env\"].exists == false' /etc/extensions-secret-debug.json")
      vm.succeed("jq -e '.sopsSecrets == {}' /etc/extensions-secret-debug.json")
    '';
  }
