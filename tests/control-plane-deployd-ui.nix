{
  pkgs,
  orchestrationModule,
}: let
  fakeDeployd = pkgs.writeShellScriptBin "fake-deployd-ui" ''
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
import os
import sys

STATE_FILE = "/tmp/fake-deployd-ui-state.json"

action = sys.argv[1]
params = json.loads(sys.argv[2])


def default_state():
    return {
        "status": "stable",
        "deploymentId": None,
        "rollbackDeadline": None,
        "lastError": None,
    }


def load_state():
    if not os.path.exists(STATE_FILE):
        return default_state()
    with open(STATE_FILE, "r", encoding="utf-8") as f:
        return json.load(f)


def save_state(state):
    with open(STATE_FILE, "w", encoding="utf-8") as f:
        json.dump(state, f)


def emit(payload, code=0):
    print(json.dumps(payload))
    raise SystemExit(code)


state = load_state()

if action == "status":
    emit({"ok": True, "state": state})

if action == "healthcheck":
    emit({"ok": True, "checkedProfiles": (params or {}).get("healthProfiles", [])})

if action == "deploy":
    if state.get("status") not in ["idle", "stable", "failed", "rolled_back"]:
        emit({"ok": False, "error": f"deployment already active in state {state.get('status')}", "state": state}, 1)
    deployment_id = "dep-ui-123"
    state.update({
        "status": "awaiting_confirmation",
        "deploymentId": deployment_id,
        "rollbackDeadline": "2099-01-01T00:00:00Z",
        "lastError": None,
    })
    save_state(state)
    emit({"ok": True, "deploymentId": deployment_id, "status": "awaiting_confirmation"})

if action == "confirm":
    deployment_id = (params or {}).get("deploymentId")
    if not deployment_id or state.get("deploymentId") != deployment_id:
        emit({"ok": False, "error": "no matching active deployment to confirm"}, 1)
    state.update({
        "status": "stable",
        "deploymentId": None,
        "rollbackDeadline": None,
        "lastError": None,
    })
    save_state(state)
    emit({"ok": True, "deploymentId": deployment_id, "status": "stable"})

if action == "rollback":
    deployment_id = (params or {}).get("deploymentId")
    if not deployment_id or state.get("deploymentId") != deployment_id:
        emit({"ok": True, "message": "no active matching deployment"})
    state.update({
        "status": "rolled_back",
        "deploymentId": None,
        "rollbackDeadline": None,
        "lastError": None,
    })
    save_state(state)
    emit({"ok": True, "deploymentId": deployment_id, "status": "rolled_back"})

emit({"ok": False, "error": f"unsupported action: {action}"}, 1)
PY
  '';
in
  pkgs.testers.runNixOSTest {
    name = "control-plane-deployd-ui";

    nodes.vm = { ... }: {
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
        jq '.deploydBin = "${fakeDeployd}/bin/fake-deployd-ui"' /etc/homelab-control-plane/config.json > /tmp/control-plane-config.json
        mv /tmp/control-plane-config.json /etc/homelab-control-plane/config.json
        systemctl restart homelab-control-plane.service
      """)

      vm.wait_for_unit("homelab-control-plane.service")
      vm.wait_for_open_port(9080)

      vm.succeed("curl -sS http://127.0.0.1:9080/api/deployd/status > /tmp/deployd-status-initial.json")
      vm.succeed("jq -e '.ok == true and .state.status == \"stable\" and .state.deploymentId == null' /tmp/deployd-status-initial.json")

      vm.succeed("curl -sS http://127.0.0.1:9080/ > /tmp/dashboard.html")
      vm.succeed("grep -F 'id=\"deployd-status\"' /tmp/dashboard.html")
      vm.succeed("grep -F 'id=\"deploy-request-btn\"' /tmp/dashboard.html")
      vm.succeed("grep -F 'id=\"deploy-confirm-btn\"' /tmp/dashboard.html")
      vm.succeed("grep -F 'id=\"deploy-rollback-btn\"' /tmp/dashboard.html")
      vm.succeed("grep -F 'function renderDeployd(payload)' /tmp/dashboard.html")
      vm.succeed("grep -F 'function refreshDeployd(showError = false)' /tmp/dashboard.html")
      vm.succeed("grep -F 'function confirmDeploy()' /tmp/dashboard.html")
      vm.succeed("grep -F 'function rollbackDeploy()' /tmp/dashboard.html")
      vm.succeed("grep -F 'DEPLOYD_ACTIVE_STATES' /tmp/dashboard.html")
      vm.succeed("grep -F 'window.setInterval(() => { refreshDeployd(); }, 5000)' /tmp/dashboard.html")
      vm.succeed("grep -F 'Candidate is awaiting operator confirmation or rollback.' /tmp/dashboard.html")

      vm.succeed("curl -sS -X POST -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/deployd/deploy > /tmp/deploy.json")
      vm.succeed("jq -e '.ok == true and .status == \"awaiting_confirmation\" and .deploymentId == \"dep-ui-123\"' /tmp/deploy.json")

      vm.succeed("curl -sS http://127.0.0.1:9080/api/deployd/status > /tmp/deployd-status-active.json")
      vm.succeed("jq -e '.ok == true and .state.status == \"awaiting_confirmation\" and .state.deploymentId == \"dep-ui-123\" and .state.rollbackDeadline == \"2099-01-01T00:00:00Z\"' /tmp/deployd-status-active.json")

      vm.succeed("curl -sS -X POST -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/deployd/deploy > /tmp/deploy-duplicate.json || true")
      vm.succeed("jq -e '.ok == false and .error == \"deployment already active in state awaiting_confirmation\"' /tmp/deploy-duplicate.json")

      vm.succeed("curl -sS -X POST -H 'Content-Type: application/json' -d '{\"deploymentId\":\"dep-ui-123\"}' http://127.0.0.1:9080/api/deployd/confirm > /tmp/confirm.json")
      vm.succeed("jq -e '.ok == true and .status == \"stable\" and .deploymentId == \"dep-ui-123\"' /tmp/confirm.json")

      vm.succeed("curl -sS http://127.0.0.1:9080/api/deployd/status > /tmp/deployd-status-stable.json")
      vm.succeed("jq -e '.ok == true and .state.status == \"stable\" and .state.deploymentId == null and .state.rollbackDeadline == null' /tmp/deployd-status-stable.json")
    '';
  }
