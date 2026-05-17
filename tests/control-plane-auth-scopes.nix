{
  pkgs,
  orchestrationModule,
}:
pkgs.testers.runNixOSTest {
  name = "control-plane-auth-scopes";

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
    vm.wait_for_unit("homelab-deployd.service")
    vm.wait_for_open_port(9080)

    vm.succeed("""
      jq '.authTokens = {
        "inventory-token": {"scopes": ["inventory:read"]},
        "deploy-token": {"scopes": ["deploy:read"]},
        "logs-token": {"scopes": ["logs:read:core"]}
      }' /etc/homelab-control-plane/config.json > /tmp/control-plane-config.json
      mv /tmp/control-plane-config.json /etc/homelab-control-plane/config.json
      systemctl restart homelab-control-plane.service
    """)

    vm.wait_for_unit("homelab-control-plane.service")
    vm.wait_for_open_port(9080)

    vm.succeed("test \"$(curl -sS -o /tmp/status-missing.json -w '%{http_code}' http://127.0.0.1:9080/api/status)\" = 401")
    vm.succeed("jq -e '.ok == false and .error == \"missing bearer token\"' /tmp/status-missing.json")
    vm.succeed("test \"$(curl -sS -o /tmp/status-invalid.json -w '%{http_code}' -H 'Authorization: Bearer invalid-token' http://127.0.0.1:9080/api/status)\" = 401")
    vm.succeed("jq -e '.ok == false and .error == \"invalid token\"' /tmp/status-invalid.json")
    vm.succeed("curl -sS -H 'Authorization: Bearer inventory-token' http://127.0.0.1:9080/api/status | jq -e '.ok == true and .deploydEnabled == true'")
    vm.succeed("curl -sS -H 'Authorization: Bearer inventory-token' http://127.0.0.1:9080/api/secrets/inventory | jq -e '.ok == true and .inventory[\"wellness-app-env\"].exists == false and (.inventory[\"wellness-app-env\"] | has(\"path\") | not) and (.inventory[\"wellness-app-env\"] | has(\"restartUnits\") | not) and (.inventory[\"wellness-app-env\"] | has(\"owner\") | not) and (.inventory[\"wellness-app-env\"] | has(\"group\") | not) and (.inventory[\"wellness-app-env\"] | has(\"mode\") | not) and (.inventory[\"wellness-app-env\"] | has(\"fileName\") | not)'")
    vm.succeed("test \"$(curl -sS -o /tmp/deploy-forbidden.json -w '%{http_code}' -H 'Authorization: Bearer inventory-token' http://127.0.0.1:9080/api/deployd/status)\" = 403")
    vm.succeed("jq -e '.ok == false and .error == \"missing required scope\" and .requiredScope == \"deploy:read\"' /tmp/deploy-forbidden.json")
    vm.succeed("curl -sS -H 'Authorization: Bearer deploy-token' http://127.0.0.1:9080/api/deployd/status | jq -e '.ok == true'" )
    vm.succeed("curl -sS -H 'Authorization: Bearer deploy-token' http://127.0.0.1:9080/api/secrets/inventory | jq -e '.ok == false and .requiredScope == \"inventory:read\"'")
    vm.succeed("curl -sS -H 'Authorization: Bearer deploy-token' 'http://127.0.0.1:9080/api/logs?unit=homelab-deployd.service&lines=5' | jq -e '.ok == false and .error == \"missing required scope\" and .requiredScope == \"logs:read:core\"'")
    vm.succeed("curl -sS -H 'Authorization: Bearer logs-token' 'http://127.0.0.1:9080/api/logs?unit=homelab-deployd.service&lines=5' | jq -e '.ok == true and .unit == \"homelab-deployd.service\"'")
    vm.succeed("curl -sS -H 'Authorization: Bearer logs-token' 'http://127.0.0.1:9080/api/logs?unit=sshd.service&lines=5' | jq -e '.ok == false and .error == \"unit not allowed\"'")
  '';
}
