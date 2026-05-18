{
  pkgs,
  extensionsPrototypeModule,
  servicesModule,
  serviceRegistryModule,
  lanHttpsProxyModule,
  routerModule,
  firewallModule,
  netnsModule,
}: let
  python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
  siteDir = pkgs.runCommand "wellness-publish-site" {} ''
    mkdir -p $out
    cat > $out/index.html <<'EOF'
    <!doctype html>
    <html><body><h1>wellness publish prototype ok</h1></body></html>
    EOF
  '';
  serverScript = pkgs.writeShellScriptBin "wellness-publish-server" ''
    cd ${siteDir}
    exec ${pkgs.python3}/bin/python3 -m http.server 18084 --bind 127.0.0.1
  '';
  serverScriptPath = builtins.unsafeDiscardStringContext "${serverScript}/bin/wellness-publish-server";
  authoritativeRoot = pkgs.runCommand "wellness-publish-fixtures" {} ''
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
      }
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
              "${serverScriptPath}"
            ]
          },
          "ports": [
            {
              "name": "http",
              "containerPort": 18084,
              "protocol": "tcp"
            }
          ]
        }
      ],
      "publishRequests": [
        {
          "host": "wellness.test.lan",
          "service": "app",
          "portName": "http",
          "access": "lan"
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
    name = "extensions-prototype-publish-lan";

    nodes.vm = {
      lib,
      config,
      ...
    }: {
      imports = [
        extensionsPrototypeModule
        servicesModule
        serviceRegistryModule
        lanHttpsProxyModule
        routerModule
        firewallModule
        netnsModule
        {
          options.homelab.aiSecrets.requests = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
          options.homelab.backups.items = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
          config.environment.etc."extensions-publish-debug.json".text = builtins.toJSON {
            apps = config.homelab.services.apps;
            lanHosts = config.homelab.services.lanHosts;
            registryServices = config.homelab.serviceRegistry.services;
          };
        }
      ];

      networking.hostName = "prototype-vm";
      system.stateVersion = "25.05";
      environment.systemPackages = [serverScript pkgs.jq];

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
      vm.wait_for_unit("extension-wellness-main-app.service")
      vm.wait_for_open_port(18084)
      vm.succeed("curl -fsS http://127.0.0.1:18084/ | grep -F 'wellness publish prototype ok'")
      vm.succeed("""jq -e '.apps[\"wellness.test.lan\"].upstream == \"http://127.0.0.1:18084\" and .apps[\"wellness.test.lan\"].access == \"lan\"' /etc/extensions-publish-debug.json""")
      vm.succeed("""jq -e '.registryServices[\"wellness.test.lan\"].exposure == \"lan\" and .lanHosts == [\"wellness.test.lan\"]' /etc/extensions-publish-debug.json""")
    '';
  }
