{
  pkgs,
  orchestrationModule,
}: let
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

with open("/tmp/fake-deployd-request.json", "w", encoding="utf-8") as f:
    json.dump({"action": action, "params": params}, f)

payload = {
    "ok": True,
    "source": "fake-deployd",
    "action": action,
}

if action == "status":
    payload["status"] = "steady"
elif action == "healthcheck":
    payload["checkedProfiles"] = (params or {}).get("healthProfiles", [])
else:
    payload["received"] = params

print(json.dumps(payload))
PY
  '';
in
  pkgs.testers.runNixOSTest {
    name = "control-plane-deployd-api-contract";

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
      vm.wait_for_unit("homelab-deployd.service")
      vm.wait_for_open_port(9080)

      vm.succeed("""
        jq '.authTokens = {
          "deploy-read-token": {"scopes": ["deploy:read"]},
          "deploy-request-token": {"scopes": ["deploy:request"]},
          "deploy-confirm-token": {"scopes": ["deploy:confirm"]},
          "rollback-token": {"scopes": ["rollback:request"]}
        }
        | .deploydBin = "${fakeDeployd}/bin/fake-deployd"
        | .confirmationTimeout = "11m"
        | .healthProfiles = ["base", "services"]' /etc/homelab-control-plane/config.json > /tmp/control-plane-config.json
        mv /tmp/control-plane-config.json /etc/homelab-control-plane/config.json
        systemctl restart homelab-control-plane.service
      """)

      vm.wait_for_unit("homelab-control-plane.service")
      vm.wait_for_open_port(9080)

      vm.succeed("test \"$(curl -sS -o /tmp/deployd-status-missing.json -w '%{http_code}' http://127.0.0.1:9080/api/deployd/status)\" = 401")
      vm.succeed("jq -e '.ok == false and .error == \"missing bearer token\"' /tmp/deployd-status-missing.json")
      vm.succeed("test \"$(curl -sS -o /tmp/deployd-status-forbidden.json -w '%{http_code}' -H 'Authorization: Bearer deploy-request-token' http://127.0.0.1:9080/api/deployd/status)\" = 403")
      vm.succeed("jq -e '.ok == false and .requiredScope == \"deploy:read\"' /tmp/deployd-status-forbidden.json")
      vm.succeed("curl -sS -H 'Authorization: Bearer deploy-read-token' http://127.0.0.1:9080/api/deployd/status > /tmp/deployd-status.json")
      vm.succeed("jq -e '.ok == true and .source == \"fake-deployd\" and .action == \"status\" and .status == \"steady\"' /tmp/deployd-status.json")
      vm.succeed("jq -e '.action == \"status\" and .params == null' /tmp/fake-deployd-request.json")

      vm.succeed("test \"$(curl -sS -o /tmp/deployd-health-forbidden.json -w '%{http_code}' -H 'Authorization: Bearer deploy-request-token' http://127.0.0.1:9080/api/deployd/health)\" = 403")
      vm.succeed("jq -e '.ok == false and .requiredScope == \"deploy:read\"' /tmp/deployd-health-forbidden.json")
      vm.succeed("curl -sS -H 'Authorization: Bearer deploy-read-token' http://127.0.0.1:9080/api/deployd/health > /tmp/deployd-health.json")
      vm.succeed("jq -e '.ok == true and .source == \"fake-deployd\" and .action == \"healthcheck\" and .checkedProfiles == [\"base\",\"services\"]' /tmp/deployd-health.json")
      vm.succeed("jq -e '.action == \"healthcheck\" and .params.healthProfiles == [\"base\",\"services\"]' /tmp/fake-deployd-request.json")

      vm.succeed("test \"$(curl -sS -o /tmp/deploy-forbidden.json -w '%{http_code}' -X POST -H 'Authorization: Bearer deploy-read-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/deployd/deploy)\" = 403")
      vm.succeed("jq -e '.ok == false and .requiredScope == \"deploy:request\"' /tmp/deploy-forbidden.json")
      vm.succeed("curl -sS -X POST -H 'Authorization: Bearer deploy-request-token' -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:9080/api/deployd/deploy > /tmp/deploy-default.json")
      vm.succeed("jq -e '.ok == true and .source == \"fake-deployd\" and .action == \"deploy\" and .received.flake == \"/tmp/nix-homelab-config\" and .received.host == \"deployd-vm\" and .received.timeout == \"11m\" and .received.healthProfiles == [\"base\",\"services\"]' /tmp/deploy-default.json")
      vm.succeed("jq -e '.action == \"deploy\" and .params.flake == \"/tmp/nix-homelab-config\" and .params.host == \"deployd-vm\" and .params.timeout == \"11m\" and .params.healthProfiles == [\"base\",\"services\"]' /tmp/fake-deployd-request.json")
      vm.succeed("curl -sS -X POST -H 'Authorization: Bearer deploy-request-token' -H 'Content-Type: application/json' -d '{\"flake\":\"/custom/flake\",\"host\":\"custom-host\",\"timeout\":\"5m\",\"healthProfiles\":[\"vpn\"]}' http://127.0.0.1:9080/api/deployd/deploy > /tmp/deploy-custom.json")
      vm.succeed("jq -e '.ok == true and .received.flake == \"/custom/flake\" and .received.host == \"custom-host\" and .received.timeout == \"5m\" and .received.healthProfiles == [\"vpn\"]' /tmp/deploy-custom.json")
      vm.succeed("jq -e '.action == \"deploy\" and .params.flake == \"/custom/flake\" and .params.host == \"custom-host\" and .params.timeout == \"5m\" and .params.healthProfiles == [\"vpn\"]' /tmp/fake-deployd-request.json")

      vm.succeed("test \"$(curl -sS -o /tmp/confirm-forbidden.json -w '%{http_code}' -X POST -H 'Authorization: Bearer rollback-token' -H 'Content-Type: application/json' -d '{\"deploymentId\":\"dep-123\"}' http://127.0.0.1:9080/api/deployd/confirm)\" = 403")
      vm.succeed("jq -e '.ok == false and .requiredScope == \"deploy:confirm\"' /tmp/confirm-forbidden.json")
      vm.succeed("curl -sS -X POST -H 'Authorization: Bearer deploy-confirm-token' -H 'Content-Type: application/json' -d '{\"deploymentId\":\"dep-123\"}' http://127.0.0.1:9080/api/deployd/confirm > /tmp/confirm.json")
      vm.succeed("jq -e '.ok == true and .source == \"fake-deployd\" and .action == \"confirm\" and .received.deploymentId == \"dep-123\"' /tmp/confirm.json")
      vm.succeed("jq -e '.action == \"confirm\" and .params.deploymentId == \"dep-123\"' /tmp/fake-deployd-request.json")

      vm.succeed("test \"$(curl -sS -o /tmp/rollback-forbidden.json -w '%{http_code}' -X POST -H 'Authorization: Bearer deploy-confirm-token' -H 'Content-Type: application/json' -d '{\"deploymentId\":\"dep-123\"}' http://127.0.0.1:9080/api/deployd/rollback)\" = 403")
      vm.succeed("jq -e '.ok == false and .requiredScope == \"rollback:request\"' /tmp/rollback-forbidden.json")
      vm.succeed("curl -sS -X POST -H 'Authorization: Bearer rollback-token' -H 'Content-Type: application/json' -d '{\"deploymentId\":\"dep-123\"}' http://127.0.0.1:9080/api/deployd/rollback > /tmp/rollback-default.json")
      vm.succeed("jq -e '.ok == true and .source == \"fake-deployd\" and .action == \"rollback\" and .received.deploymentId == \"dep-123\" and .received.reason == \"control-plane\"' /tmp/rollback-default.json")
      vm.succeed("jq -e '.action == \"rollback\" and .params.deploymentId == \"dep-123\" and .params.reason == \"control-plane\"' /tmp/fake-deployd-request.json")
      vm.succeed("curl -sS -X POST -H 'Authorization: Bearer rollback-token' -H 'Content-Type: application/json' -d '{\"deploymentId\":\"dep-456\",\"reason\":\"operator-request\"}' http://127.0.0.1:9080/api/deployd/rollback > /tmp/rollback-custom.json")
      vm.succeed("jq -e '.ok == true and .received.deploymentId == \"dep-456\" and .received.reason == \"operator-request\"' /tmp/rollback-custom.json")
      vm.succeed("jq -e '.action == \"rollback\" and .params.deploymentId == \"dep-456\" and .params.reason == \"operator-request\"' /tmp/fake-deployd-request.json")
    '';
  }
