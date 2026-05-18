{
  pkgs,
  orchestrationModule,
}:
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
        "extensions-write-token": {"label": "extensions-write", "scopes": ["extensions:write"]}
      }
      | .extensionRequestStoreFile = "/tmp/control-plane-store/extension-requests.json"
      | .extensionRequestTargetHosts = ["deployd-vm"]
      | .approvedExtensionSources = {
          "music-playlists-pack": {
            "approvedRevisions": ["90163149478f58fe4c4e4b8a150d7330f752f188"]
          },
          "nfc-music-proxy-pack": {
            "approvedRevisions": ["db65277abda07491b9f6d374b1bc76bbb6156d8a"]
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
          }
        }' /etc/homelab-control-plane/config.json > /tmp/control-plane-config.json
      mv /tmp/control-plane-config.json /etc/homelab-control-plane/config.json
      rm -rf /tmp/control-plane-store
      systemctl restart homelab-control-plane.service
    """)

    vm.wait_for_unit("homelab-control-plane.service")
    vm.wait_for_open_port(9080)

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
    vm.succeed("""jq -e '.ok == true and .request.requestId == "music-playlists-canary-request" and .audit[0].action == "created" and .audit[0].actor == "extensions-write"' /tmp/ext-get.json""")
    vm.succeed("test \"$(stat -c '%a' /tmp/control-plane-store)\" = 700")
    vm.succeed("test \"$(stat -c '%a' /tmp/control-plane-store/extension-requests.json)\" = 600")

    vm.succeed("curl -sS -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/validate > /tmp/ext-validate.json")
    vm.succeed("""jq -e '.ok == true and .validation.ok == true and .audit[-1].action == "validated" and .audit[-1].actor == "extensions-write"' /tmp/ext-validate.json""")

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
