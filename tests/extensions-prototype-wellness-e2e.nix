{
  pkgs,
  extensionsPrototypeModule,
  secretsInterfaceModule,
}: let
  python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
  runtimeCommandJson = builtins.toJSON [
    "/run/current-system/sw/bin/sh"
    "-c"
    "set -e; cat \"$CREDENTIALS_DIRECTORY/app-env\" > \"$STATE_DIRECTORY/secret.txt\"; cd \"$STATE_DIRECTORY\"; printf '<!doctype html><html><body><h1>wellness e2e ok</h1></body></html>\\n' > index.html; exec /run/current-system/sw/bin/python3 -m http.server 18086 --bind 127.0.0.1"
  ];
  authoritativeRoot = pkgs.runCommand "wellness-e2e-fixtures" {} ''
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

    cat > $out/ir/wellness-main.json <<'EOF'
    {
      "apiVersion": "extension-ir/v1alpha1",
      "kind": "ExtensionIR",
      "instanceId": "wellness-main",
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
              "containerPort": 18086,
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
in
  pkgs.testers.runNixOSTest {
    name = "extensions-prototype-wellness-e2e";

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
        allowedLogUnits = ["extension-wellness-main-app.service"];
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
      environment.systemPackages = [pkgs.bash pkgs.python3 pkgs.curl pkgs.jq fakeFulfillSecret];
      environment.etc."homelab/user-managed.nix".text = "{}\n";
      environment.etc."homelab-control-plane/config.json".text = controlPlaneConfig;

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
      vm.wait_for_unit("homelab-control-plane.service")
      vm.wait_for_open_port(9080)
      vm.succeed("curl -fsS http://127.0.0.1:9080/api/secrets/inventory | jq -e '.ok == true and .inventory[\"wellness-app-env\"].exists == false'")
      vm.succeed("curl -fsS http://127.0.0.1:9080/api/secrets/pending | jq -e '.ok == true and .pending == [\"wellness-app-env\"]'")
      vm.fail("systemctl is-active --quiet extension-wellness-main-app.service")
      vm.fail("systemctl is-failed --quiet extension-wellness-main-app.service")
      vm.fail("curl --max-time 2 -fsS http://127.0.0.1:18086/")

      vm.succeed("""curl -fsS -X POST -H 'Content-Type: application/json' -d '{\"secretName\":\"wellness-app-env\",\"value\":\"wellness-secret-value\"}' http://127.0.0.1:9080/api/secrets/fulfill | jq -e '.ok == true and .secretName == \"wellness-app-env\" and .exists == true and .pendingSecretCount == 0'""")

      vm.wait_until_succeeds("systemctl is-active extension-wellness-main-app.service")
      vm.wait_for_open_port(18086)
      vm.succeed("curl -fsS http://127.0.0.1:18086/ | grep -F 'wellness e2e ok'")
      vm.succeed("python3 - <<'PY'\nfrom pathlib import Path\ncontent = Path('/var/lib/extension-wellness-main-app-data/secret.txt').read_text()\nassert 'wellness-secret-value' in content, repr(content)\nPY")
      vm.succeed("curl -fsS http://127.0.0.1:9080/api/secrets/inventory | jq -e '.ok == true and .inventory[\"wellness-app-env\"].exists == true'")
      vm.succeed("curl -fsS http://127.0.0.1:9080/api/secrets/pending | jq -e '.ok == true and .pending == []'")
    '';
  }
