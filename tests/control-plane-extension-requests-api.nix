{
  pkgs,
  orchestrationModule,
}:
let
  makeGenericWebRequests = pkgs.writeText "make-generic-web-extension-requests.py" ''
    import json
    settings = json.load(open('${../tests/fixtures/extensions/generic-web-flake-app-settings.valid.json}', 'r', encoding='utf-8'))
    base = {
      "apiVersion": "homelab.extensionRequest/v1alpha1",
      "kind": "ExtensionInstanceRequest",
      "requestId": "generic-web-canary-request",
      "mode": "canary",
      "enabled": True,
      "targetHost": "deployd-vm",
      "sourceId": "wellness-web-app",
      "revision": "0123456789abcdef0123456789abcdef01234567",
      "packId": "generic-web-flake-app",
      "instanceId": "generic-web-canary",
      "settings": settings,
      "logicalSecrets": {"session-secret": "wellness-session-secret"},
      "publish": {"host": "wellness-canary.mundus.in", "access": "lan"}
    }
    json.dump(base, open('/tmp/generic-web-valid.json', 'w', encoding='utf-8'))

    bad_source = json.loads(json.dumps(base))
    bad_source["requestId"] = "generic-web-source-mismatch"
    bad_source["instanceId"] = "generic-web-source-mismatch"
    bad_source["settings"]["flake"]["sourceId"] = "music-playlists-pack"
    json.dump(bad_source, open('/tmp/generic-web-source-mismatch.json', 'w', encoding='utf-8'))

    bad_dsn = json.loads(json.dumps(base))
    bad_dsn["requestId"] = "generic-web-bad-dsn"
    bad_dsn["instanceId"] = "generic-web-bad-dsn"
    bad_dsn["settings"]["env"]["APP_ENV"] = "postgres://user:pass@example.invalid/db"
    json.dump(bad_dsn, open('/tmp/generic-web-bad-dsn.json', 'w', encoding='utf-8'))

    bad_path = json.loads(json.dumps(base))
    bad_path["requestId"] = "generic-web-bad-path"
    bad_path["instanceId"] = "generic-web-bad-path"
    bad_path["settings"]["server"]["workingDir"] = "/tmp/app"
    json.dump(bad_path, open('/tmp/generic-web-bad-path.json', 'w', encoding='utf-8'))
  '';
in
pkgs.testers.runNixOSTest {
  name = "control-plane-extension-requests-api";

  nodes.vm = {...}: {
    imports = [
      ../hosts/deployd-vm
      orchestrationModule
    ];
  };

  testScript = ''
    start_all()

    vm.wait_for_unit("multi-user.target")
    vm.wait_for_unit("homelab-control-plane.service")
    vm.wait_for_open_port(9080)

    vm.succeed("""
      jq '.authTokens = {
        "extensions-read-token": {"label": "extensions-read", "scopes": ["extensions:read"]},
        "extensions-write-token": {"label": "extensions-write", "scopes": ["extensions:write"]},
        "extensions-approve-token": {"label": "extensions-approve", "scopes": ["extensions:approve"]}
      }
      | .extensionRequestStoreFile = "/tmp/control-plane-store/extension-requests.json"
      | .extensionRequestTargetHosts = ["deployd-vm"]
      | .genericWebFlakeAppSettingsSchema = "${../schemas/extensions/generic-web-flake-app-settings-v1alpha1.schema.json}"
      | .approvedExtensionSources = {
          "music-playlists-pack": {
            "approvedRevisions": ["90163149478f58fe4c4e4b8a150d7330f752f188"]
          },
          "nfc-music-proxy-pack": {
            "approvedRevisions": ["db65277abda07491b9f6d374b1bc76bbb6156d8a"]
          },
          "wellness-web-app": {
            "approvedRevisions": ["0123456789abcdef0123456789abcdef01234567"]
          }
        }
      | .approvedExtensionPacks = {
          "music-playlists": {
            "logicalSecrets": [],
            "approvedSourceIds": ["music-playlists-pack"]
          },
          "nfc-music-proxy": {
            "logicalSecrets": [
              {"name": "proxy-token", "required": true},
              {"name": "music-assistant-token", "required": true}
            ],
            "approvedSourceIds": ["nfc-music-proxy-pack"]
          },
          "generic-web-flake-app": {
            "logicalSecrets": [
              {"name": "session-secret", "required": true}
            ],
            "approvedSourceIds": ["wellness-web-app"]
          }
        }' /etc/homelab-control-plane/config.json > /tmp/control-plane-config.json
      mv /tmp/control-plane-config.json /etc/homelab-control-plane/config.json
      rm -rf /tmp/control-plane-store
      systemctl restart homelab-control-plane.service
    """)

    vm.wait_for_unit("homelab-control-plane.service")
    vm.wait_for_open_port(9080)

    vm.succeed("curl -sS http://127.0.0.1:9080/ > /tmp/dashboard.html")
    vm.succeed("grep -F 'id=\"section-extensions\"' /tmp/dashboard.html")
    vm.succeed("grep -F 'id=\"extension-requests\"' /tmp/dashboard.html")
    vm.succeed("grep -F 'function renderExtensionRequests(payload)' /tmp/dashboard.html")
    vm.succeed("grep -F 'function approveExtensionRequest(btn)' /tmp/dashboard.html")
    vm.succeed("grep -F '/api/extensions/requests/' /tmp/dashboard.html")

    vm.succeed("test \"$(curl -sS -o /tmp/ext-list-missing.json -w '%{http_code}' http://127.0.0.1:9080/api/extensions/requests)\" = 401")
    vm.succeed("jq -e '.ok == false and .error == \"missing bearer token\"' /tmp/ext-list-missing.json")

    vm.succeed("test \"$(curl -sS -o /tmp/ext-create-forbidden.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-read-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests)\" = 403")
    vm.succeed("jq -e '.ok == false and .requiredScope == \"extensions:write\"' /tmp/ext-create-forbidden.json")

    vm.succeed("curl -sS -H 'Authorization: Bearer extensions-read-token' http://127.0.0.1:9080/api/extensions/requests | jq -e '.ok == true and .summary.total == 0 and .items == []'")

    vm.succeed("""curl -sS -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' -d '{
      "apiVersion":"homelab.extensionRequest/v1alpha1",
      "kind":"ExtensionInstanceRequest",
      "requestId":"music-playlists-canary-request",
      "mode":"canary",
      "enabled":true,
      "targetHost":"deployd-vm",
      "sourceId":"music-playlists-pack",
      "revision":"90163149478f58fe4c4e4b8a150d7330f752f188",
      "packId":"music-playlists",
      "instanceId":"music-playlists-canary",
      "settings":{"listenPort":18092},
      "publish":{"host":"music-playlists-canary.mundus.in","access":"lan"}
    }' http://127.0.0.1:9080/api/extensions/requests > /tmp/ext-create-valid.json""")
    vm.succeed("""jq -e '.ok == true and .state == "validated" and .validation.ok == true and .request.requestId == "music-playlists-canary-request" and .request.targetHost == "deployd-vm" and .request.publish.access == "lan"' /tmp/ext-create-valid.json""")

    vm.succeed("curl -sS -H 'Authorization: Bearer extensions-read-token' http://127.0.0.1:9080/api/extensions/requests > /tmp/ext-list.json")
    vm.succeed("""jq -e '.ok == true and .summary.total == 1 and .summary.validated == 1 and .items[0].requestId == "music-playlists-canary-request" and .items[0].validationOk == true' /tmp/ext-list.json""")

    vm.succeed("curl -sS -H 'Authorization: Bearer extensions-read-token' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request > /tmp/ext-get.json")
    vm.succeed("""jq -e '.ok == true and .request.requestId == "music-playlists-canary-request" and .audit[0].action == "created" and .audit[0].actor == "extensions-write" and .request.instanceId == "music-playlists-canary" and .request.sourceId == "music-playlists-pack" and .request.packId == "music-playlists" and .request.publish.host == "music-playlists-canary.mundus.in" and .approvalFresh == false' /tmp/ext-get.json""")
    vm.fail("grep -F '/run/secrets' /tmp/ext-get.json")
    vm.fail("grep -F 'Bearer' /tmp/ext-get.json")
    vm.succeed("test \"$(stat -c '%a' /tmp/control-plane-store)\" = 700")
    vm.succeed("test \"$(stat -c '%a' /tmp/control-plane-store/extension-requests.json)\" = 600")

    vm.succeed("curl -sS -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/validate > /tmp/ext-validate.json")
    vm.succeed("""jq -e '.ok == true and .validation.ok == true and .audit[-1].action == "validated" and .audit[-1].actor == "extensions-write"' /tmp/ext-validate.json""")

    vm.succeed("test \"$(curl -sS -o /tmp/ext-approve-forbidden.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/approve)\" = 403")
    vm.succeed("jq -e '.ok == false and .requiredScope == \"extensions:approve\"' /tmp/ext-approve-forbidden.json")
    vm.succeed("curl -sS -X POST -H 'Authorization: Bearer extensions-approve-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/approve > /tmp/ext-approve.json")
    vm.succeed("""jq -e '.ok == true and .approval.approved == true and .approvalFresh == true and .audit[-1].action == "approved" and .audit[-1].actor == "extensions-approve"' /tmp/ext-approve.json""")
    vm.fail("grep -F '/run/secrets' /tmp/ext-approve.json")
    vm.fail("grep -F 'Bearer' /tmp/ext-approve.json")

    vm.succeed("${pkgs.python3}/bin/python3 ${makeGenericWebRequests}")
    vm.succeed("""curl -sS -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' --data @/tmp/generic-web-valid.json http://127.0.0.1:9080/api/extensions/requests > /tmp/generic-web-valid-response.json""")
    vm.succeed("""jq -e '.ok == true and .state == "validated" and .validation.ok == true and .request.packId == "generic-web-flake-app" and .request.settings.flake.sourceId == "wellness-web-app"' /tmp/generic-web-valid-response.json""")
    vm.succeed("""curl -sS -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/generic-web-canary-request/validate > /tmp/generic-web-revalidate.json""")
    vm.succeed("""jq -e '.ok == true and .validation.ok == true' /tmp/generic-web-revalidate.json""")

    vm.succeed("""test "$(curl -sS -o /tmp/generic-web-source-mismatch-response.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' --data @/tmp/generic-web-source-mismatch.json http://127.0.0.1:9080/api/extensions/requests)" = 400""")
    vm.succeed("""jq -e '.ok == false and .error == "generic-web-flake-app settings flake.sourceId must match request sourceId"' /tmp/generic-web-source-mismatch-response.json""")
    vm.succeed("""test "$(curl -sS -o /tmp/generic-web-bad-dsn-response.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' --data @/tmp/generic-web-bad-dsn.json http://127.0.0.1:9080/api/extensions/requests)" = 400""")
    vm.succeed("""jq -e '.ok == false and (.error | contains("secret-like value is not allowed in settings"))' /tmp/generic-web-bad-dsn-response.json""")
    vm.succeed("""test "$(curl -sS -o /tmp/generic-web-bad-path-response.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' --data @/tmp/generic-web-bad-path.json http://127.0.0.1:9080/api/extensions/requests)" = 400""")
    vm.succeed("""jq -e '.ok == false and (.error | contains("generic-web-flake-app settings failed schema validation"))' /tmp/generic-web-bad-path-response.json""")

    vm.succeed("""test "$(curl -sS -o /tmp/ext-invalid-field.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' -d '{
      "apiVersion":"homelab.extensionRequest/v1alpha1",
      "kind":"ExtensionInstanceRequest",
      "requestId":"bad-field-request",
      "mode":"canary",
      "enabled":true,
      "targetHost":"deployd-vm",
      "sourceId":"music-playlists-pack",
      "revision":"90163149478f58fe4c4e4b8a150d7330f752f188",
      "packId":"music-playlists",
      "instanceId":"bad-field-instance",
      "settings":{},
      "coreMutations":{"homelab.core.network.router":{"enable":false}}
    }' http://127.0.0.1:9080/api/extensions/requests)" = 400""")
    vm.succeed("""jq -e '.ok == false and .error == "unsupported field: coreMutations"' /tmp/ext-invalid-field.json""")
    vm.fail("grep -F 'Traceback' /tmp/ext-invalid-field.json")
    vm.fail("grep -F '/nix/store' /tmp/ext-invalid-field.json")

    vm.succeed("""test "$(curl -sS -o /tmp/ext-invalid-host.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' -d '{
      "apiVersion":"homelab.extensionRequest/v1alpha1",
      "kind":"ExtensionInstanceRequest",
      "requestId":"bad-host-request",
      "mode":"canary",
      "enabled":true,
      "targetHost":"dawnstar",
      "sourceId":"music-playlists-pack",
      "revision":"90163149478f58fe4c4e4b8a150d7330f752f188",
      "packId":"music-playlists",
      "instanceId":"bad-host-instance",
      "settings":{}
    }' http://127.0.0.1:9080/api/extensions/requests)" = 400""")
    vm.succeed("""jq -e '.ok == false and .error == "target host not allowed"' /tmp/ext-invalid-host.json""")

    vm.succeed("""test "$(curl -sS -o /tmp/ext-invalid-publish-host.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' -d '{
      "apiVersion":"homelab.extensionRequest/v1alpha1",
      "kind":"ExtensionInstanceRequest",
      "requestId":"bad-publish-request",
      "mode":"canary",
      "enabled":true,
      "targetHost":"deployd-vm",
      "sourceId":"music-playlists-pack",
      "revision":"90163149478f58fe4c4e4b8a150d7330f752f188",
      "packId":"music-playlists",
      "instanceId":"bad-publish-instance",
      "settings":{},
      "publish":{"host":"bad/host value","access":"lan"}
    }' http://127.0.0.1:9080/api/extensions/requests)" = 400""")
    vm.succeed("""jq -e '.ok == false and .error == "invalid publish host"' /tmp/ext-invalid-publish-host.json""")

    vm.succeed("""test "$(curl -sS -o /tmp/ext-mismatched-source-pack.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' -d '{
      "apiVersion":"homelab.extensionRequest/v1alpha1",
      "kind":"ExtensionInstanceRequest",
      "requestId":"mismatched-source-pack-request",
      "mode":"canary",
      "enabled":true,
      "targetHost":"deployd-vm",
      "sourceId":"music-playlists-pack",
      "revision":"90163149478f58fe4c4e4b8a150d7330f752f188",
      "packId":"nfc-music-proxy",
      "instanceId":"mismatched-source-pack-instance",
      "settings":{},
      "logicalSecrets":{"proxy-token":"proxy-token","music-assistant-token":"music-assistant-token"}
    }' http://127.0.0.1:9080/api/extensions/requests)" = 400""")
    vm.succeed("""jq -e '.ok == false and .error == "sourceId is not approved for packId"' /tmp/ext-mismatched-source-pack.json""")

    vm.succeed("""test "$(curl -sS -o /tmp/ext-primary.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' -d '{
      "apiVersion":"homelab.extensionRequest/v1alpha1",
      "kind":"ExtensionInstanceRequest",
      "requestId":"primary-request",
      "mode":"primary",
      "enabled":true,
      "targetHost":"deployd-vm",
      "sourceId":"music-playlists-pack",
      "revision":"90163149478f58fe4c4e4b8a150d7330f752f188",
      "packId":"music-playlists",
      "instanceId":"primary-instance",
      "settings":{}
    }' http://127.0.0.1:9080/api/extensions/requests)" = 400""")
    vm.succeed("""jq -e '.ok == false and .error == "only canary mode is allowed in phase1"' /tmp/ext-primary.json""")

    vm.succeed("""test "$(curl -sS -o /tmp/ext-public.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' -d '{
      "apiVersion":"homelab.extensionRequest/v1alpha1",
      "kind":"ExtensionInstanceRequest",
      "requestId":"public-request",
      "mode":"canary",
      "enabled":true,
      "targetHost":"deployd-vm",
      "sourceId":"music-playlists-pack",
      "revision":"90163149478f58fe4c4e4b8a150d7330f752f188",
      "packId":"music-playlists",
      "instanceId":"public-instance",
      "settings":{},
      "publish":{"host":"public.mundus.in","access":"public"}
    }' http://127.0.0.1:9080/api/extensions/requests)" = 400""")
    vm.succeed("""jq -e '.ok == false and .error == "public access is not allowed in phase1"' /tmp/ext-public.json""")

    vm.succeed("""test "$(curl -sS -o /tmp/ext-missing-secret.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' -d '{
      "apiVersion":"homelab.extensionRequest/v1alpha1",
      "kind":"ExtensionInstanceRequest",
      "requestId":"nfc-missing-secret-request",
      "mode":"canary",
      "enabled":true,
      "targetHost":"deployd-vm",
      "sourceId":"nfc-music-proxy-pack",
      "revision":"db65277abda07491b9f6d374b1bc76bbb6156d8a",
      "packId":"nfc-music-proxy",
      "instanceId":"nfc-music-proxy-canary",
      "settings":{}
    }' http://127.0.0.1:9080/api/extensions/requests)" = 400""")
    vm.succeed("""jq -e '.ok == false and .error == "missing required logical secrets" and .missingLogicalSecrets == ["proxy-token","music-assistant-token"]' /tmp/ext-missing-secret.json""")

    vm.succeed("""test "$(curl -sS -o /tmp/ext-secretlike-settings.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' -d '{
      "apiVersion":"homelab.extensionRequest/v1alpha1",
      "kind":"ExtensionInstanceRequest",
      "requestId":"secretlike-settings-request",
      "mode":"canary",
      "enabled":true,
      "targetHost":"deployd-vm",
      "sourceId":"music-playlists-pack",
      "revision":"90163149478f58fe4c4e4b8a150d7330f752f188",
      "packId":"music-playlists",
      "instanceId":"secretlike-settings-instance",
      "settings":{"credentials":{"accessToken":"should-not-be-here"}}
    }' http://127.0.0.1:9080/api/extensions/requests)" = 400""")
    vm.succeed("""jq -e '.ok == false and (.error | startswith("secret-like field is not allowed in settings:"))' /tmp/ext-secretlike-settings.json""")

    vm.succeed("""${pkgs.python3}/bin/python3 -c 'import json; payload = {"apiVersion": "homelab.extensionRequest/v1alpha1", "kind": "ExtensionInstanceRequest", "requestId": "oversized-request", "mode": "canary", "enabled": True, "targetHost": "deployd-vm", "sourceId": "music-playlists-pack", "revision": "90163149478f58fe4c4e4b8a150d7330f752f188", "packId": "music-playlists", "instanceId": "oversized-instance", "settings": {"blob": "x" * 20000}}; json.dump(payload, open("/tmp/ext-oversized.json", "w", encoding="utf-8"))' && test "$(curl -sS -o /tmp/ext-oversized-response.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' --data @/tmp/ext-oversized.json http://127.0.0.1:9080/api/extensions/requests)" = 400""")
    vm.succeed("""jq -e '.ok == false and .error == "extension request too large"' /tmp/ext-oversized-response.json""")

    vm.succeed("""test "$(curl -sS -o /tmp/ext-invalid-request-id-path.json -w '%{http_code}' -H 'Authorization: Bearer extensions-read-token' http://127.0.0.1:9080/api/extensions/requests/not-valid/request)" = 404""")

    vm.succeed("""jq -e '.requests["music-playlists-canary-request"].audit | length >= 2' /tmp/control-plane-store/extension-requests.json""")
  '';
}
