{
  pkgs,
  orchestrationModule,
}:
pkgs.testers.runNixOSTest {
  name = "control-plane-services-ui";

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
      } | .services = [
        {
          "kind": "service",
          "host": "home-assistant.mundus.in",
          "access": "lan+vpn",
          "upstream": "http://10.27.0.2:8123",
          "websockets": true
        },
        {
          "kind": "app",
          "host": "wellness.mundus.in",
          "access": "public",
          "upstream": "http://127.0.0.1:8091",
          "websockets": false
        },
        {
          "kind": "app",
          "host": "register.mundus.in",
          "access": "lan",
          "upstream": "http://127.0.0.1:8096",
          "websockets": false
        }
      ]' /etc/homelab-control-plane/config.json > /tmp/control-plane-config.json
      mv /tmp/control-plane-config.json /etc/homelab-control-plane/config.json
      systemctl restart homelab-control-plane.service
    """)

    vm.wait_for_unit("homelab-control-plane.service")
    vm.wait_for_open_port(9080)

    vm.succeed("curl -sS -H 'Authorization: Bearer inventory-token' http://127.0.0.1:9080/api/services > /tmp/services.json")
    vm.succeed("jq -e '.ok == true' /tmp/services.json")
    vm.succeed("jq -e '.summary.total == 3 and .summary.services == 1 and .summary.apps == 2 and .summary.public == 1 and .summary.lanVpn == 1 and .summary.lan == 1 and .summary.websockets == 1' /tmp/services.json")
    vm.succeed("jq -e '(.byKind.service | length) == 1 and (.byKind.app | length) == 2' /tmp/services.json")
    vm.succeed("jq -e '.byKind.service[0].host == \"home-assistant.mundus.in\" and .byKind.app[0].host == \"wellness.mundus.in\"' /tmp/services.json")

    vm.succeed("curl -sS http://127.0.0.1:9080/ > /tmp/dashboard.html")
    vm.succeed("grep -F 'Published endpoints grouped by type and access policy.' /tmp/dashboard.html")
    vm.succeed("grep -F 'function renderServices(payload)' /tmp/dashboard.html")
    vm.succeed("grep -F 'Core / packaged services' /tmp/dashboard.html")
    vm.succeed("grep -F 'Apps / custom endpoints' /tmp/dashboard.html")
    vm.succeed("grep -F 'summary-chip' /tmp/dashboard.html")
  '';
}
