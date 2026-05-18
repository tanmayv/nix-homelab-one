{
  pkgs,
  extensionsPrototypeModule,
  servicesModule,
  serviceRegistryModule,
  lanHttpsProxyModule,
  routerModule,
  firewallModule,
  netnsModule,
  backupsModule,
}: let
  python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
  nfcMusicProxyPython = pkgs.python3.withPackages (ps: [ps.aiohttp]);
  runtimeCommandJson = builtins.toJSON [
    "/run/current-system/sw/bin/sh"
    "-c"
    "set -e; export LISTEN_HOST=127.0.0.1 LISTEN_PORT=18087 TAGS_FILE=\"$STATE_DIRECTORY/tags.json\" PROXY_TOKEN_FILE=\"$CREDENTIALS_DIRECTORY/proxy-token\" MA_BASE_URL=http://127.0.0.1:18095 HEOS_HOST=127.0.0.1 HEOS_PORT=51255 LOG_LEVEL=INFO; exec /run/current-system/sw/bin/run-nfc-music-proxy-real"
  ];
  authoritativeRoot = pkgs.runCommand "nfc-music-proxy-ops-fixtures" {} ''
    mkdir -p $out/extensions/instances $out/packs/nfc-music-proxy $out/ir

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
      ],
      "healthChecks": [
        {
          "type": "http",
          "service": "app",
          "portName": "http",
          "path": "/health",
          "expect": 200
        }
      ],
      "publishRequests": [
        {
          "host": "nfc-player.test.lan",
          "service": "app",
          "portName": "http",
          "access": "lan"
        }
      ],
      "backupItems": [
        {
          "service": "app",
          "stateDir": "data",
          "recoveryNote": "restore tags.json before starting the service so tag bindings persist"
        }
      ]
    }
    EOF

    ${python}/bin/python ${../scripts/validate-extension-schemas.py} \
      ${../schemas/extensions/source-registry-v1alpha1.schema.json} $out/extensions/sources.json \
      ${../schemas/extensions/instance-v1alpha1.schema.json} $out/extensions/instances/nfc-music-proxy-main.json \
      ${../schemas/extensions/pack-metadata-v1alpha1.schema.json} $out/packs/nfc-music-proxy/homelab-pack.json \
      ${../schemas/extensions/extension-ir-v1alpha1.schema.json} $out/ir/nfc-music-proxy-main.json \
      --dir-schema ${../schemas/extensions/instance-v1alpha1.schema.json} $out/extensions/instances \
      --cross-check $out/extensions/sources.json $out/extensions/instances/nfc-music-proxy-main.json $out/packs/nfc-music-proxy/homelab-pack.json $out/ir/nfc-music-proxy-main.json
  '';
  runRealProxy = pkgs.writeShellScriptBin "run-nfc-music-proxy-real" ''
    exec ${nfcMusicProxyPython}/bin/python3 /etc/nfc-music-proxy/proxy.py
  '';
in
  pkgs.testers.runNixOSTest {
    name = "extensions-prototype-nfc-music-proxy-ops";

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
        backupsModule
        {
          options.homelab.aiSecrets.requests = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
          config.environment.etc."extensions-nfc-ops-debug.json".text = builtins.toJSON {
            apps = config.homelab.services.apps;
            lanHosts = config.homelab.services.lanHosts;
            registryServices = config.homelab.serviceRegistry.services;
            healthChecks = config.homelab.extensionsPrototype.loweredHealthChecks;
            backupItems = config.homelab.backups.items;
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

      homelab.backups.enable = true;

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
      vm.succeed("curl -fsS http://127.0.0.1:18087/ | grep -F 'NFC Music Proxy'")
      vm.succeed("""curl -fsS -H 'X-Proxy-Token: proxy-secret-value' http://127.0.0.1:18087/health | jq -e '.tags == 0 and .active_player == \"\" and .ma_ok == false'""")
      vm.succeed("""jq -e '.apps[\"nfc-player.test.lan\"].upstream == "http://127.0.0.1:18087" and .apps[\"nfc-player.test.lan\"].access == "lan"' /etc/extensions-nfc-ops-debug.json""")
      vm.succeed("""jq -e '.registryServices[\"nfc-player.test.lan\"].exposure == "lan" and .lanHosts == ["nfc-player.test.lan"]' /etc/extensions-nfc-ops-debug.json""")
      vm.succeed("""jq -e '.healthChecks == [{"type":"http","service":"app","unit":"extension-nfc-music-proxy-main-app.service","portName":"http","path":"/health","expect":200,"url":"http://127.0.0.1:18087/health","port":18087}]' /etc/extensions-nfc-ops-debug.json""")
      vm.succeed("""jq -e '.backupItems["extension-nfc-music-proxy-main-app-data"].paths == ["/var/lib/extension-nfc-music-proxy-main-app-data"] and .backupItems["extension-nfc-music-proxy-main-app-data"].services == ["extension-nfc-music-proxy-main-app.service"] and .backupItems["extension-nfc-music-proxy-main-app-data"].recoveryNotes == ["restore tags.json before starting the service so tag bindings persist"]' /etc/extensions-nfc-ops-debug.json""")
      vm.succeed("""jq -e '.items["extension-nfc-music-proxy-main-app-data"].paths == ["/var/lib/extension-nfc-music-proxy-main-app-data"] and .items["extension-nfc-music-proxy-main-app-data"].services == ["extension-nfc-music-proxy-main-app.service"]' /etc/homelab-backups/manifest.json""")
    '';
  }
