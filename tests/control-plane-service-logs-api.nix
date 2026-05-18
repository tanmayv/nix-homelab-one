{
  pkgs,
  orchestrationModule,
}: let
  fakeLogEmitter = pkgs.writeShellScript "fake-log-emitter" ''
    printf '\033[31mansi\033[0m\tOK\n'
    printf 'Authorization: top-secret-header\n'
    printf 'Bearer very-secret-token\n'
    printf 'token=abc123\n'
    printf '/run/secrets/demo\n'
    printf '/nix/store/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-secret-path\n'
    while true; do sleep 3600; done
  '';
in
pkgs.testers.runNixOSTest {
  name = "control-plane-service-logs-api";

  nodes.vm = { ... }: {
    imports = [
      ../hosts/deployd-vm
      orchestrationModule
    ];

    systemd.services.fake-log-emitter = {
      description = "Fake service log emitter";
      wantedBy = ["multi-user.target"];
      after = ["multi-user.target"];
      serviceConfig = {
        Type = "simple";
        ExecStart = fakeLogEmitter;
        Restart = "always";
        RestartSec = "1s";
      };
    };
  };

  testScript = ''
    start_all()

    vm.wait_for_unit("multi-user.target")
    vm.wait_for_unit("homelab-control-plane.service")
    vm.wait_for_unit("fake-log-emitter.service")
    vm.wait_for_open_port(9080)

    vm.succeed("""
      jq '.authTokens = {
        "logs-token": {"scopes": ["logs:read:core"]}
      }
      | .allowedLogUnits = ["fake-log-emitter.service"]
      | .serviceLogs = {
        "homelab-mcp.mundus.in": {
          "kind": "app",
          "access": "lan+vpn",
          "unit": "fake-log-emitter.service"
        },
        "denied.mundus.in": {
          "kind": "app",
          "access": "lan",
          "unit": "not-allowed.service"
        }
      }' /etc/homelab-control-plane/config.json > /tmp/control-plane-config.json
      mv /tmp/control-plane-config.json /etc/homelab-control-plane/config.json
      systemctl restart homelab-control-plane.service
    """)

    vm.wait_for_unit("homelab-control-plane.service")
    vm.wait_for_open_port(9080)

    vm.succeed("test \"$(curl -sS -o /tmp/service-logs-missing.json -w '%{http_code}' 'http://127.0.0.1:9080/api/logs/service?host=homelab-mcp.mundus.in&lines=20')\" = 401")
    vm.succeed("jq -e '.ok == false and .error == \"missing bearer token\"' /tmp/service-logs-missing.json")

    vm.succeed("curl -sS -H 'Authorization: Bearer logs-token' 'http://127.0.0.1:9080/api/logs/service?host=homelab-mcp.mundus.in&lines=999' > /tmp/service-logs.json")
    vm.succeed("jq -e '.ok == true and .host == \"homelab-mcp.mundus.in\" and .kind == \"app\" and .access == \"lan+vpn\" and .lines == 200 and (.text | type == \"string\")' /tmp/service-logs.json")
    vm.fail("grep -F 'Authorization' /tmp/service-logs.json")
    vm.fail("grep -F 'Bearer' /tmp/service-logs.json")
    vm.fail("grep -F '/run/secrets' /tmp/service-logs.json")
    vm.fail("grep -F '/nix/store' /tmp/service-logs.json")
    vm.fail("grep -F 'token=abc123' /tmp/service-logs.json")
    vm.succeed("grep -F '[REDACTED_HEADER]' /tmp/service-logs.json")
    vm.succeed("grep -F '[REDACTED_BEARER]' /tmp/service-logs.json")
    vm.succeed("grep -F '[REDACTED_TOKEN]' /tmp/service-logs.json")
    vm.succeed("grep -F '[REDACTED_SECRET_PATH]' /tmp/service-logs.json")
    vm.succeed("grep -F '[REDACTED_NIX_STORE_PATH]' /tmp/service-logs.json")

    vm.succeed("curl -sS -H 'Authorization: Bearer logs-token' 'http://127.0.0.1:9080/api/logs/service?host=homelab-mcp.mundus.in&lines=oops' > /tmp/service-logs-invalid-lines.json")
    vm.succeed("jq -e '.ok == true and .lines == 50' /tmp/service-logs-invalid-lines.json")

    vm.succeed("curl -sS -H 'Authorization: Bearer logs-token' 'http://127.0.0.1:9080/api/logs/service?host=unknown.mundus.in&lines=20' > /tmp/service-logs-unknown.json")
    vm.succeed("jq -e '.ok == false and .error == \"service logs not allowed for host\" and .host == \"unknown.mundus.in\"' /tmp/service-logs-unknown.json")
    vm.fail("grep -F 'Traceback' /tmp/service-logs-unknown.json")
    vm.fail("grep -F '/nix/store' /tmp/service-logs-unknown.json")
    vm.fail("grep -F '/run/secrets' /tmp/service-logs-unknown.json")

    vm.succeed("curl -sS -H 'Authorization: Bearer logs-token' 'http://127.0.0.1:9080/api/logs/service?host=denied.mundus.in&lines=20' > /tmp/service-logs-denied-unit.json")
    vm.succeed("jq -e '.ok == false and .error == \"service logs unit not allowed\" and .host == \"denied.mundus.in\"' /tmp/service-logs-denied-unit.json")
    vm.fail("grep -F 'Traceback' /tmp/service-logs-denied-unit.json")
    vm.fail("grep -F '/nix/store' /tmp/service-logs-denied-unit.json")
    vm.fail("grep -F '/run/secrets' /tmp/service-logs-denied-unit.json")

    vm.succeed("""
      jq '.journalctlBin = "/run/current-system/sw/bin/false"' /etc/homelab-control-plane/config.json > /tmp/control-plane-config.json
      mv /tmp/control-plane-config.json /etc/homelab-control-plane/config.json
      systemctl restart homelab-control-plane.service
    """)
    vm.wait_for_unit("homelab-control-plane.service")
    vm.wait_for_open_port(9080)

    vm.succeed("curl -sS -H 'Authorization: Bearer logs-token' 'http://127.0.0.1:9080/api/logs/service?host=homelab-mcp.mundus.in&lines=20' > /tmp/service-logs-journalctl-failed.json")
    vm.succeed("jq -e '.ok == false and .error == \"journalctl failed\" and .host == \"homelab-mcp.mundus.in\" and (.text | type == \"string\")' /tmp/service-logs-journalctl-failed.json")
    vm.fail("grep -F 'Traceback' /tmp/service-logs-journalctl-failed.json")
    vm.fail("grep -F '/nix/store' /tmp/service-logs-journalctl-failed.json")
    vm.fail("grep -F '/run/secrets' /tmp/service-logs-journalctl-failed.json")
  '';
}
