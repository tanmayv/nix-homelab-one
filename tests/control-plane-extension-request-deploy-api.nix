{
  pkgs,
  orchestrationModule,
}:
let
  fakeDeployd = pkgs.writeShellScriptBin "fake-deployd" ''
    set -euo pipefail

    action=""
    params='null'

    while [ "$#" -gt 0 ]; do
      case "$1" in
        request)
          shift
          ;;
        --action)
          action="$2"
          shift 2
          ;;
        --params)
          params="$2"
          shift 2
          ;;
        *)
          shift
          ;;
      esac
    done

    ${pkgs.python3}/bin/python3 - "$action" "$params" <<'PY'
import json
import sys

action = sys.argv[1]
params = json.loads(sys.argv[2])

with open("/tmp/fake-extension-deployd-request.json", "w", encoding="utf-8") as f:
    json.dump({"action": action, "params": params}, f)

mode = None
try:
    with open("/tmp/fake-extension-deployd-mode", "r", encoding="utf-8") as f:
        mode = f.read().strip() or None
except FileNotFoundError:
    mode = None

if action == "status":
    payload = {
        "ok": True,
        "state": {
            "status": "idle",
            "deploymentId": None,
        },
        "stderr": "Bearer never-return-this",
        "socketPath": "/run/homelab-deployd.sock",
    }
elif action == "deploy" and mode == "missing-deployment-id":
    payload = {
        "ok": True,
        "status": "awaiting_confirmation",
        "deploymentId": None,
        "stderr": "Authorization: Bearer secret-token",
        "socketPath": "/run/homelab-deployd.sock",
    }
elif action == "deploy":
    payload = {
        "ok": True,
        "status": "awaiting_confirmation",
        "deploymentId": "dep-ext-123",
        "stderr": "Authorization: Bearer secret-token",
        "socketPath": "/run/homelab-deployd.sock",
        "flake": "/tmp/nix-homelab-config",
        "command": ["nixos-rebuild", "switch"],
    }
elif action == "confirm":
    payload = {
        "ok": True,
        "status": "stable",
        "deploymentId": (params or {}).get("deploymentId"),
        "stderr": "/nix/store/very-secret",
    }
elif action == "rollback":
    payload = {
        "ok": True,
        "status": "rolled_back",
        "deploymentId": (params or {}).get("deploymentId"),
        "stderr": "/run/secrets/nope",
    }
else:
    payload = {"ok": False, "error": "unsupported action"}

print(json.dumps(payload))
PY
  '';
in
pkgs.testers.runNixOSTest {
  name = "control-plane-extension-request-deploy-api";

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
        "extensions-approve-token": {"label": "extensions-approve", "scopes": ["extensions:approve"]},
        "extensions-deploy-token": {"label": "extensions-deploy", "scopes": ["extensions:deploy"]},
        "extensions-confirm-token": {"label": "extensions-confirm", "scopes": ["extensions:confirm"]},
        "extensions-rollback-token": {"label": "extensions-rollback", "scopes": ["extensions:rollback"]}
      }
      | .deploydBin = "${fakeDeployd}/bin/fake-deployd"
      | .defaultFlake = "/tmp/nix-homelab-config"
      | .confirmationTimeout = "11m"
      | .healthProfiles = ["base", "services"]
      | .extensionApprovalTtlSeconds = 300
      | .extensionRequestStoreFile = "/tmp/control-plane-store/extension-requests.json"
      | .extensionRequestTargetHosts = ["deployd-vm"]
      | .approvedExtensionSources = {
          "music-playlists-pack": {
            "approvedRevisions": ["90163149478f58fe4c4e4b8a150d7330f752f188"]
          }
        }
      | .approvedExtensionPacks = {
          "music-playlists": {
            "logicalSecrets": [],
            "approvedSourceIds": ["music-playlists-pack"]
          }
        }' /etc/homelab-control-plane/config.json > /tmp/control-plane-config.json
      mv /tmp/control-plane-config.json /etc/homelab-control-plane/config.json
      rm -rf /tmp/control-plane-store
      systemctl restart homelab-control-plane.service
    """)

    vm.wait_for_unit("homelab-control-plane.service")
    vm.wait_for_open_port(9080)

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
    }' http://127.0.0.1:9080/api/extensions/requests > /tmp/ext-phase2-create.json""")
    vm.succeed("""jq -e '.ok == true and .requestHash != null and .approval == null and .deployment == null' /tmp/ext-phase2-create.json""")

    vm.succeed("test \"$(curl -sS -o /tmp/ext-approve-forbidden.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-read-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/approve)\" = 403")
    vm.succeed("""jq -e '.ok == false and .requiredScope == "extensions:approve"' /tmp/ext-approve-forbidden.json""")

    vm.succeed("curl -sS -X POST -H 'Authorization: Bearer extensions-approve-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/approve > /tmp/ext-approve.json")
    vm.succeed("""jq -e '.ok == true and .approval.approved == true and .approvalFresh == true and .approval.requestHash == .requestHash' /tmp/ext-approve.json""")

    vm.succeed("""${pkgs.python3}/bin/python3 -c 'import json; path = "/tmp/control-plane-store/extension-requests.json"; data = json.load(open(path, "r", encoding="utf-8")); data["requests"]["music-playlists-canary-request"]["approval"]["approvedAt"] = "2000-01-01T00:00:00Z"; json.dump(data, open(path, "w", encoding="utf-8"))'""")
    vm.succeed("test \"$(curl -sS -o /tmp/ext-deploy-stale.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-deploy-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/deploy)\" = 409")
    vm.succeed("""jq -e '.ok == false and .error == "extension request approval is missing or stale"' /tmp/ext-deploy-stale.json""")
    vm.fail("grep -F 'Traceback' /tmp/ext-deploy-stale.json")
    vm.fail("grep -F '/nix/store' /tmp/ext-deploy-stale.json")

    vm.succeed("curl -sS -X POST -H 'Authorization: Bearer extensions-approve-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/approve > /tmp/ext-approve-fresh.json")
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
      "settings":{"listenPort":18093},
      "publish":{"host":"music-playlists-canary.mundus.in","access":"lan"}
    }' http://127.0.0.1:9080/api/extensions/requests > /tmp/ext-update-invalidates-approval.json""")
    vm.succeed("""jq -e '.ok == true and .approval.approved == false and .approval.invalidatedReason == "request-updated" and .deployment == null' /tmp/ext-update-invalidates-approval.json""")
    vm.succeed("curl -sS -H 'Authorization: Bearer extensions-read-token' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request > /tmp/ext-get-after-update.json")
    vm.succeed("""jq -e '.ok == true and .approvalFresh == false and .request.settings.listenPort == 18093' /tmp/ext-get-after-update.json""")
    vm.succeed("test \"$(curl -sS -o /tmp/ext-deploy-after-update.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-deploy-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/deploy)\" = 409")
    vm.succeed("""jq -e '.ok == false and .error == "extension request approval is missing or stale"' /tmp/ext-deploy-after-update.json""")

    vm.succeed("curl -sS -X POST -H 'Authorization: Bearer extensions-approve-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/approve > /tmp/ext-approve-final.json")
    vm.succeed("test \"$(curl -sS -o /tmp/ext-deploy-forbidden.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-approve-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/deploy)\" = 403")
    vm.succeed("""jq -e '.ok == false and .requiredScope == "extensions:deploy"' /tmp/ext-deploy-forbidden.json""")

    vm.succeed("printf '%s' 'missing-deployment-id' > /tmp/fake-extension-deployd-mode")
    vm.succeed("test \"$(curl -sS -o /tmp/ext-deploy-invalid.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-deploy-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/deploy)\" = 502")
    vm.succeed("""jq -e '.ok == false and .error == "extension deploy request failed"' /tmp/ext-deploy-invalid.json""")
    vm.fail("grep -F '/run/homelab-deployd.sock' /tmp/ext-deploy-invalid.json")
    vm.fail("grep -F 'Authorization' /tmp/ext-deploy-invalid.json")
    vm.fail("grep -F 'Bearer' /tmp/ext-deploy-invalid.json")
    vm.succeed("curl -sS -H 'Authorization: Bearer extensions-read-token' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request > /tmp/ext-get-after-invalid-deploy.json")
    vm.succeed("""jq -e '.ok == true and .deployment == null and .approvalFresh == true' /tmp/ext-get-after-invalid-deploy.json""")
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
      "settings":{"listenPort":18095},
      "publish":{"host":"music-playlists-canary.mundus.in","access":"lan"}
    }' http://127.0.0.1:9080/api/extensions/requests > /tmp/ext-update-after-invalid-deploy.json""")
    vm.succeed("""jq -e '.ok == true and .approval.approved == false and .approval.invalidatedReason == "request-updated" and .deployment == null and .request.settings.listenPort == 18095' /tmp/ext-update-after-invalid-deploy.json""")
    vm.succeed("rm -f /tmp/fake-extension-deployd-mode")
    vm.succeed("curl -sS -X POST -H 'Authorization: Bearer extensions-approve-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/approve > /tmp/ext-approve-after-invalid-update.json")

    vm.succeed("""curl -sS -X POST -H 'Authorization: Bearer extensions-deploy-token' -H 'Content-Type: application/json' -d '{"flake":"/should/not/override","host":"nope","healthProfiles":["vpn"],"timeout":"1m"}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/deploy > /tmp/ext-deploy.json""")
    vm.succeed("""jq -e '.ok == true and .requestId == "music-playlists-canary-request" and .deployment.status == "awaiting_confirmation" and .deployment.deploymentId == "dep-ext-123" and .message == "extension deploy requested" and (. | has("stderr") | not) and (. | has("socketPath") | not) and (. | has("flake") | not) and (. | has("command") | not)' /tmp/ext-deploy.json""")
    vm.fail("grep -F '/run/homelab-deployd.sock' /tmp/ext-deploy.json")
    vm.fail("grep -F 'Authorization' /tmp/ext-deploy.json")
    vm.fail("grep -F 'Bearer' /tmp/ext-deploy.json")
    vm.succeed("""jq -e '.action == "deploy" and .params.flake == "/tmp/nix-homelab-config" and .params.host == "deployd-vm" and .params.timeout == "11m" and .params.healthProfiles == ["base","services"]' /tmp/fake-extension-deployd-request.json""")

    vm.succeed("curl -sS -H 'Authorization: Bearer extensions-read-token' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request > /tmp/ext-get-after-deploy.json")
    vm.succeed("""jq -e '.ok == true and .deployment.status == "awaiting_confirmation" and .deployment.deploymentId == "dep-ext-123" and .approvalFresh == true' /tmp/ext-get-after-deploy.json""")

    vm.succeed("""test "$(curl -sS -o /tmp/ext-update-active.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-write-token' -H 'Content-Type: application/json' -d '{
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
      "settings":{"listenPort":18094}
    }' http://127.0.0.1:9080/api/extensions/requests)" = 409""")
    vm.succeed("""jq -e '.ok == false and .error == "cannot update request with active deployment"' /tmp/ext-update-active.json""")

    vm.succeed("test \"$(curl -sS -o /tmp/ext-confirm-forbidden.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-deploy-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/confirm)\" = 403")
    vm.succeed("""jq -e '.ok == false and .requiredScope == "extensions:confirm"' /tmp/ext-confirm-forbidden.json""")
    vm.succeed("curl -sS -X POST -H 'Authorization: Bearer extensions-confirm-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/confirm > /tmp/ext-confirm.json")
    vm.succeed("""jq -e '.ok == true and .deployment.status == "confirmed" and .deployment.deploymentId == "dep-ext-123" and .message == "extension deployment confirmed" and (. | has("stderr") | not)' /tmp/ext-confirm.json""")
    vm.fail("grep -F '/nix/store' /tmp/ext-confirm.json")
    vm.succeed("""jq -e '.action == "confirm" and .params.deploymentId == "dep-ext-123"' /tmp/fake-extension-deployd-request.json""")

    vm.succeed("curl -sS -X POST -H 'Authorization: Bearer extensions-deploy-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/deploy > /tmp/ext-deploy-second.json")
    vm.succeed("""jq -e '.ok == true and .deployment.status == "awaiting_confirmation" and .deployment.deploymentId == "dep-ext-123"' /tmp/ext-deploy-second.json""")

    vm.succeed("test \"$(curl -sS -o /tmp/ext-rollback-forbidden.json -w '%{http_code}' -X POST -H 'Authorization: Bearer extensions-confirm-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/rollback)\" = 403")
    vm.succeed("""jq -e '.ok == false and .requiredScope == "extensions:rollback"' /tmp/ext-rollback-forbidden.json""")
    vm.succeed("""curl -sS -X POST -H 'Authorization: Bearer extensions-rollback-token' -H 'Content-Type: application/json' -d '{"reason":"operator-request"}' http://127.0.0.1:9080/api/extensions/requests/music-playlists-canary-request/rollback > /tmp/ext-rollback.json""")
    vm.succeed("""jq -e '.ok == true and .deployment.status == "rolled_back" and .deployment.deploymentId == "dep-ext-123" and .message == "extension deployment rolled back" and (. | has("stderr") | not)' /tmp/ext-rollback.json""")
    vm.fail("grep -F '/run/secrets' /tmp/ext-rollback.json")
    vm.succeed("""jq -e '.action == "rollback" and .params.deploymentId == "dep-ext-123" and .params.reason == "operator-request"' /tmp/fake-extension-deployd-request.json""")

    vm.succeed("curl -sS -H 'Authorization: Bearer extensions-read-token' http://127.0.0.1:9080/api/extensions/requests > /tmp/ext-list-final.json")
    vm.succeed("""jq -e '.ok == true and .items[0].approvalApproved == true and .items[0].approvalFresh == true and .items[0].deploymentStatus == "rolled_back" and .items[0].deploymentId == "dep-ext-123"' /tmp/ext-list-final.json""")
    vm.succeed("""jq -e '.requests["music-playlists-canary-request"].audit | map(.action) | index("approved") != null and index("deploy-requested") != null and index("confirm") != null and index("rollback") != null' /tmp/control-plane-store/extension-requests.json""")
  '';
}
