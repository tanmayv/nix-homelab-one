{
  pkgs,
  orchestrationModule,
}:
pkgs.testers.runNixOSTest {
  name = "control-plane-secrets-ui";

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
      jq '.authTokens = {
        "inventory-token": {"scopes": ["inventory:read"]}
      }' /etc/homelab-control-plane/config.json > /tmp/control-plane-config.json
      mv /tmp/control-plane-config.json /etc/homelab-control-plane/config.json
      systemctl restart homelab-control-plane.service
    """)

    vm.wait_for_unit("homelab-control-plane.service")
    vm.wait_for_open_port(9080)

    vm.succeed("curl -sS -H 'Authorization: Bearer inventory-token' http://127.0.0.1:9080/api/secrets/inventory > /tmp/secrets.json")
    vm.succeed("jq -e '.ok == true and .summary.total == 2 and .summary.pending == 1 and .summary.present == 1' /tmp/secrets.json")
    vm.succeed("jq -e '(.items | length) == 2 and .items[0].name == \"forgejo-initial-admin-password\" and .items[1].name == \"wellness-app-env\"' /tmp/secrets.json")
    vm.succeed("jq -e '.items[0].exists == true and .items[1].exists == false' /tmp/secrets.json")
    vm.succeed("jq -e '.inventory[\"wellness-app-env\"].requestedBy == \"wellness-main\" and .inventory[\"forgejo-initial-admin-password\"].app == \"forgejo\"' /tmp/secrets.json")

    vm.succeed("curl -sS http://127.0.0.1:9080/ > /tmp/dashboard.html")
    vm.succeed("grep -F 'Pending and fulfilled secret requests. Values are write-only and never shown back.' /tmp/dashboard.html")
    vm.succeed("grep -F 'function renderSecrets(payload)' /tmp/dashboard.html")
    vm.succeed("grep -F 'Pending requests' /tmp/dashboard.html")
    vm.succeed("grep -F 'Present secrets' /tmp/dashboard.html")
  '';
}
