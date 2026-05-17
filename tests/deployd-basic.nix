{
  pkgs,
  orchestrationModule,
}:
pkgs.testers.runNixOSTest {
  name = "deployd-basic";

  nodes.vm = {...}: {
    imports = [
      ../hosts/deployd-vm
      orchestrationModule
    ];
  };

  testScript = ''
    start_all()

    vm.wait_for_unit("multi-user.target")
    vm.wait_for_unit("homelab-deployd.service")
    vm.wait_for_unit("homelab-control-plane.service")
    vm.wait_for_unit("nginx.service")
    vm.wait_for_open_port(80)
    vm.wait_for_open_port(9080)

    vm.succeed("curl -fsS http://127.0.0.1/ | grep -F 'deployd vm ok'")
    vm.succeed("homelab-deployd request --action status | jq -e '.ok == true'")
    vm.succeed("homelab-deployd list-generations | jq -e '.ok == true'")
    vm.succeed("homelab-deployd request --action healthcheck --params '{\"healthProfiles\":[\"base\",\"ingress\"]}' | jq -e '.ok == true'")
    vm.succeed("curl -fsS http://127.0.0.1:9080/api/status | jq -e '.ok == true and .deploydEnabled == true and .secretRequestCount == 2 and .pendingSecretCount == 1'")
    vm.succeed("curl -fsS http://127.0.0.1:9080/api/secrets/inventory | jq -e '.ok == true and .inventory[\"wellness-app-env\"].requestedBy == \"wellness-main\" and .inventory[\"wellness-app-env\"].description == \"runtime <unsafe> & blob\" and .inventory[\"wellness-app-env\"].exists == false and .inventory[\"forgejo-initial-admin-password\"].exists == true and (.inventory[\"wellness-app-env\"] | has(\"path\") | not) and (.inventory[\"wellness-app-env\"] | has(\"restartUnits\") | not) and (.inventory[\"wellness-app-env\"] | has(\"owner\") | not) and (.inventory[\"wellness-app-env\"] | has(\"group\") | not) and (.inventory[\"wellness-app-env\"] | has(\"mode\") | not) and (.inventory[\"wellness-app-env\"] | has(\"fileName\") | not)'")
    vm.succeed("curl -fsS http://127.0.0.1:9080/ | grep -F 'function escapeHtml'")
    vm.succeed("curl -fsS http://127.0.0.1:9080/ | grep -F '/api/secrets/inventory'")
    vm.succeed("curl -fsS http://127.0.0.1:9080/ | grep -F '/api/secrets/fulfill'")
    vm.succeed("curl -fsS http://127.0.0.1:9080/api/deployd/status | jq -e '.ok == true'")
    vm.succeed("curl -fsS 'http://127.0.0.1:9080/api/logs?unit=homelab-deployd.service&lines=20' | jq -e '.ok == true and .unit == \"homelab-deployd.service\"'")
    vm.succeed("curl -sS 'http://127.0.0.1:9080/api/logs?unit=sshd.service&lines=20' | jq -e '.ok == false and .error == \"unit not allowed\"'")
    vm.succeed("test -S /run/homelab-deployd.sock")
    vm.succeed("test -f /var/lib/homelab-deployd/state.json")
    vm.succeed("jq -e '.status | type == \"string\"' /var/lib/homelab-deployd/state.json")
  '';
}
