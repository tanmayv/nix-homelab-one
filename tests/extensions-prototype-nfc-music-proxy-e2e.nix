{
  pkgs,
  extensionsPrototypeModule,
  secretsInterfaceModule,
}: let
  python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
  nfcMusicProxyPython = pkgs.python3.withPackages (ps: [ps.aiohttp]);
  runtimeCommandJson = builtins.toJSON [
    "/run/current-system/sw/bin/sh"
    "-c"
    "set -e; export LISTEN_HOST=127.0.0.1 LISTEN_PORT=18087 TAGS_FILE=\"$STATE_DIRECTORY/tags.json\" PROXY_TOKEN_FILE=\"$CREDENTIALS_DIRECTORY/proxy-token\" MA_BASE_URL=http://127.0.0.1:18095 HEOS_HOST=127.0.0.1 HEOS_PORT=51255 LOG_LEVEL=INFO; exec /run/current-system/sw/bin/run-nfc-music-proxy-real"
  ];
  authoritativeRoot = pkgs.runCommand "nfc-music-proxy-e2e-fixtures" {} ''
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
  fakeFulfillSecret = pkgs.writeShellScriptBin "fake-fulfill-secret" ''
    set -euo pipefail
    secret_name="$1"
    mode="''${2-}"
    if [ "$mode" != "--stdin" ]; then
      echo "expected --stdin" >&2
      exit 2
    fi
    secret_value="$(cat)"
    if [ -n "''${AI_SECRETS_DIRECTORY:-}" ] && [ -n "''${AI_SECRET_FILE_NAME:-}" ]; then
      mkdir -p "$AI_SECRETS_DIRECTORY"
      printf 'fulfilled\n' > "$AI_SECRETS_DIRECTORY/$AI_SECRET_FILE_NAME"
    fi
    if [ -n "''${AI_SECRET_RUNTIME_PATH:-}" ]; then
      mkdir -p "$(dirname "$AI_SECRET_RUNTIME_PATH")"
      printf '%s\n' "$secret_value" > "$AI_SECRET_RUNTIME_PATH"
    fi
  '';
  runRealProxy = pkgs.writeShellScriptBin "run-nfc-music-proxy-real" ''
    exec ${nfcMusicProxyPython}/bin/python3 /etc/nfc-music-proxy/proxy.py
  '';
in
  pkgs.testers.runNixOSTest {
    name = "extensions-prototype-nfc-music-proxy-e2e";

    nodes.vm = {
      lib,
      config,
      ...
    }: let
      controlPlaneConfig = builtins.toJSON {
        bindAddress = "127.0.0.1";
        port = 9080;
        hostname = "prototype-vm";
        domain = null;
        leasesFile = "/var/lib/dnsmasq/dnsmasq.leases";
        deploydEnabled = false;
        deploydBin = "/run/current-system/sw/bin/homelab-deployd";
        journalctlBin = "${pkgs.systemd}/bin/journalctl";
        systemctlBin = "${pkgs.systemd}/bin/systemctl";
        nixBin = "${pkgs.nix}/bin/nix";
        userManagedFile = "/etc/homelab/user-managed.nix";
        managedUsers = ["root"];
        defaultFlake = "/tmp/nix-homelab-config";
        confirmationTimeout = "10m";
        healthProfiles = [];
        fulfillSecretScript = "${fakeFulfillSecret}/bin/fake-fulfill-secret";
        aiSecretsDirectory = "/tmp/fake-ai-secrets";
        services = [];
        dnsRecords = [];
        pendingSecrets = config.homelab.aiSecrets.pending;
        secretInventory = config.homelab.aiSecrets.inventory;
        allowedLogUnits = ["extension-nfc-music-proxy-main-app.service"];
      };
    in {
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
        }
      ];

      networking.hostName = "prototype-vm";
      system.stateVersion = "25.05";
      environment.systemPackages = [pkgs.bash pkgs.curl pkgs.jq fakeFulfillSecret runRealProxy];
      environment.etc."homelab/user-managed.nix".text = "{}\n";
      environment.etc."homelab-control-plane/config.json".text = controlPlaneConfig;
      environment.etc."nfc-music-proxy/proxy.py".source = ../source-code/nfc-music-proxy/proxy.py;

      system.activationScripts.extensions-prototype-e2e-fixtures = ''
        mkdir -p /tmp/fake-ai-secrets /run/secrets
      '';

      systemd.services.homelab-control-plane = {
        description = "Prototype control plane API";
        wantedBy = ["multi-user.target"];
        after = ["network-online.target"];
        wants = ["network-online.target"];
        serviceConfig = {
          Type = "simple";
          ExecStart = "${pkgs.python3}/bin/python3 ${../core/control-plane.py} --config /etc/homelab-control-plane/config.json";
          Restart = "always";
          RestartSec = "3s";
          User = "root";
          Group = "root";
        };
      };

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
      vm.wait_for_unit("homelab-control-plane.service")
      vm.wait_for_open_port(9080)
      vm.succeed("curl -fsS http://127.0.0.1:9080/api/secrets/inventory | jq -e '.ok == true and .inventory[\"nfc-music-proxy-token\"].exists == false'")
      vm.succeed("curl -fsS http://127.0.0.1:9080/api/secrets/pending | jq -e '.ok == true and .pending == [\"nfc-music-proxy-token\"]'")
      vm.fail("systemctl is-active --quiet extension-nfc-music-proxy-main-app.service")
      vm.fail("systemctl is-failed --quiet extension-nfc-music-proxy-main-app.service")
      vm.fail("curl --max-time 2 -fsS -H 'X-Proxy-Token: proxy-secret-value' http://127.0.0.1:18087/tags")

      vm.succeed("""curl -fsS -X POST -H 'Content-Type: application/json' -d '{\"secretName\":\"nfc-music-proxy-token\",\"value\":\"proxy-secret-value\"}' http://127.0.0.1:9080/api/secrets/fulfill | jq -e '.ok == true and .secretName == \"nfc-music-proxy-token\" and .exists == true and .pendingSecretCount == 0 and .restartedUnits == [\"extension-nfc-music-proxy-main-app.service\"]'""")

      vm.wait_until_succeeds("systemctl is-active extension-nfc-music-proxy-main-app.service")
      vm.wait_for_open_port(18087)
      vm.fail("curl --max-time 2 -fsS http://127.0.0.1:18087/tags")
      vm.succeed("curl -fsS http://127.0.0.1:18087/ | grep -F 'NFC Music Proxy'")
      vm.succeed("curl -fsS -H 'X-Proxy-Token: proxy-secret-value' http://127.0.0.1:18087/tags | jq -e '. == {}'")
      vm.succeed("""curl -fsS -X POST -H 'X-Proxy-Token: proxy-secret-value' -H 'Content-Type: application/json' -d '{\"type\":\"playlist\",\"uri\":\"library://playlist/123\",\"player_id\":\"denon-test\"}' http://127.0.0.1:18087/tag/04-a1-b2-c3 | jq -e '.tag_id == \"04-a1-b2-c3\" and .mapping.uri == \"library://playlist/123\"'""")
      vm.succeed("curl -fsS -H 'X-Proxy-Token: proxy-secret-value' http://127.0.0.1:18087/tags | jq -e '.[\"04-a1-b2-c3\"].type == \"playlist\" and .[\"04-a1-b2-c3\"].player_id == \"denon-test\"'")
      vm.succeed("jq -e '.[\"04-a1-b2-c3\"].uri == \"library://playlist/123\"' /var/lib/extension-nfc-music-proxy-main-app-data/tags.json")
      vm.succeed("curl -fsS http://127.0.0.1:9080/api/secrets/inventory | jq -e '.ok == true and .inventory[\"nfc-music-proxy-token\"].exists == true'")
      vm.succeed("curl -fsS http://127.0.0.1:9080/api/secrets/pending | jq -e '.ok == true and .pending == []'")
    '';
  }
