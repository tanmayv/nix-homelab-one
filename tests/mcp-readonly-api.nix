{
  pkgs,
  orchestrationModule,
  mcpModule,
}: let
  invalidJsonServer = pkgs.writeText "invalid-json-server.py" ''
    from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, format, *args):
            return

        def do_GET(self):
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(b"not-json")

    ThreadingHTTPServer(("127.0.0.1", 9082), Handler).serve_forever()
  '';

  richControlPlaneServer = pkgs.writeText "rich-control-plane-server.py" ''
    import json
    from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

    RESPONSES = {
        "/api/secrets/inventory": {
            "ok": True,
            "summary": {"total": 1, "pending": 1, "present": 0},
            "items": [
                {
                    "name": "demo-secret",
                    "app": "demo-app",
                    "requestedBy": "demo-instance",
                    "description": "demo secret",
                    "exists": False,
                    "path": "/run/secrets/demo-secret",
                    "owner": "root",
                    "group": "root",
                    "mode": "0400",
                    "fileName": "demo.yaml",
                    "restartUnits": ["demo.service"],
                    "token": "secret-token",
                }
            ],
        },
    }

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, format, *args):
            return

        def do_GET(self):
            payload = RESPONSES.get(self.path, {"ok": False, "error": "not found"})
            self.send_response(200 if self.path in RESPONSES else 404)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(json.dumps(payload).encode("utf-8"))

    ThreadingHTTPServer(("127.0.0.1", 9083), Handler).serve_forever()
  '';

  authControlPlaneServer = pkgs.writeText "auth-control-plane-server.py" ''
    import json
    import os
    from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

    EXPECTED = "Bearer mcp-test-token"
    COUNT_FILE = "/run/mcp-auth-backend-count"
    AUTH_FILE = "/run/mcp-auth-backend-last-auth"

    def write_count(value):
        with open(COUNT_FILE, "w", encoding="utf-8") as f:
            f.write(str(value))

    def read_count():
        try:
            with open(COUNT_FILE, "r", encoding="utf-8") as f:
                return int((f.read() or "0").strip() or "0")
        except Exception:
            return 0

    write_count(0)

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, format, *args):
            return

        def do_GET(self):
            auth = self.headers.get("Authorization", "")
            with open(AUTH_FILE, "w", encoding="utf-8") as f:
                f.write(auth)
            write_count(read_count() + 1)
            if auth != EXPECTED:
                self.send_response(401)
                self.send_header("Content-Type", "application/json")
                self.end_headers()
                self.wfile.write(json.dumps({"ok": False, "error": "missing bearer token"}).encode("utf-8"))
                return
            if self.path != "/api/status":
                self.send_response(404)
                self.send_header("Content-Type", "application/json")
                self.end_headers()
                self.wfile.write(json.dumps({"ok": False, "error": "not found"}).encode("utf-8"))
                return
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(json.dumps({
                "ok": True,
                "hostname": "auth-fixture",
                "domain": "mundus.in",
                "version": "auth-fixture",
                "deploydEnabled": True,
                "serviceCount": 1,
                "dnsRecordCount": 0,
                "secretRequestCount": 0,
                "pendingSecretCount": 0,
            }).encode("utf-8"))

    ThreadingHTTPServer(("127.0.0.1", 9084), Handler).serve_forever()
  '';

  nestedDeploydControlPlaneServer = pkgs.writeText "nested-deployd-control-plane-server.py" ''
    import json
    from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, format, *args):
            return

        def do_GET(self):
            if self.path != "/api/deployd/status":
                self.send_response(404)
                self.send_header("Content-Type", "application/json")
                self.end_headers()
                self.wfile.write(json.dumps({"ok": False, "error": "not found"}).encode("utf-8"))
                return
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.end_headers()
            self.wfile.write(json.dumps({
                "ok": True,
                "state": {
                    "status": "candidate-pending-confirm",
                    "deploymentId": "dep-nested-123",
                    "candidateGeneration": 42,
                },
            }).encode("utf-8"))

    ThreadingHTTPServer(("127.0.0.1", 9085), Handler).serve_forever()
  '';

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
    name = "mcp-readonly-api";

    nodes.vm = { lib, ... }: {
      imports = [
        ../hosts/deployd-vm
        orchestrationModule
        mcpModule
      ];

      homelab.core.mcp.readOnly.enable = true;
      homelab.core.mcp.readOnly.allowedTools = [
        "get_status"
        "list_services"
        "list_secret_requests"
        "get_deployd_status"
        "get_deployd_health"
        "get_service_logs"
      ];

      systemd.services.invalid-json-server = {
        description = "Invalid JSON backend fixture";
        wantedBy = ["multi-user.target"];
        after = ["network-online.target"];
        wants = ["network-online.target"];
        serviceConfig = {
          Type = "simple";
          ExecStart = "${pkgs.python3}/bin/python3 ${invalidJsonServer}";
          Restart = "always";
          RestartSec = "1s";
        };
      };

      systemd.services.rich-control-plane-server = {
        description = "Rich control-plane backend fixture";
        wantedBy = ["multi-user.target"];
        after = ["network-online.target"];
        wants = ["network-online.target"];
        serviceConfig = {
          Type = "simple";
          ExecStart = "${pkgs.python3}/bin/python3 ${richControlPlaneServer}";
          Restart = "always";
          RestartSec = "1s";
        };
      };

      systemd.services.auth-control-plane-server = {
        description = "Auth-requiring control-plane backend fixture";
        wantedBy = ["multi-user.target"];
        after = ["network-online.target"];
        wants = ["network-online.target"];
        serviceConfig = {
          Type = "simple";
          ExecStart = "${pkgs.python3}/bin/python3 ${authControlPlaneServer}";
          Restart = "always";
          RestartSec = "1s";
        };
      };

      systemd.services.nested-deployd-control-plane-server = {
        description = "Nested deployd status backend fixture";
        wantedBy = ["multi-user.target"];
        after = ["network-online.target"];
        wants = ["network-online.target"];
        serviceConfig = {
          Type = "simple";
          ExecStart = "${pkgs.python3}/bin/python3 ${nestedDeploydControlPlaneServer}";
          Restart = "always";
          RestartSec = "1s";
        };
      };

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
      vm.wait_for_unit("homelab-mcp-readonly.service")
      vm.wait_for_unit("invalid-json-server.service")
      vm.wait_for_unit("rich-control-plane-server.service")
      vm.wait_for_unit("auth-control-plane-server.service")
      vm.wait_for_unit("fake-log-emitter.service")
      vm.wait_for_open_port(9080)
      vm.wait_for_open_port(9091)
      vm.wait_for_open_port(9082)
      vm.wait_for_open_port(9083)
      vm.wait_for_open_port(9084)
      vm.wait_for_open_port(9085)

      vm.succeed("""
        printf 'mcp-test-token\n' > /run/mcp-auth-token
        chmod 0644 /run/mcp-auth-token
        : > /run/mcp-empty-token
        chmod 0644 /run/mcp-empty-token
        printf 'secret\n' > /run/mcp-unreadable-token
        chmod 000 /run/mcp-unreadable-token
      """)

      vm.succeed("""
        jq '.services = [
          {"kind":"service","host":"ha.mundus.in","access":"lan+vpn","upstream":"http://127.0.0.1:8123","websockets":true},
          {"kind":"app","host":"hello.mundus.in","access":"lan","upstream":"http://127.0.0.1:8088","websockets":false}
        ]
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
      vm.wait_for_unit("homelab-mcp-readonly.service")
      vm.wait_for_open_port(9091)

      vm.succeed("curl -sS http://127.0.0.1:9091/health | jq -e '.ok == true and .service == \"homelab-mcp-readonly\"'")
      vm.succeed("ss -ltn '( sport = :9091 )' | grep -F '127.0.0.1:9091'")
      vm.fail("ss -ltn '( sport = :9091 )' | grep -F '0.0.0.0:9091'")

      vm.succeed("systemctl cat homelab-mcp-readonly.service > /tmp/mcp-unit.txt")
      vm.succeed("grep -F 'DynamicUser=true' /tmp/mcp-unit.txt")
      vm.succeed("grep -F 'NoNewPrivileges=true' /tmp/mcp-unit.txt")
      vm.succeed("grep -F 'ProtectSystem=strict' /tmp/mcp-unit.txt")
      vm.succeed("grep -F 'ProtectHome=true' /tmp/mcp-unit.txt")
      vm.succeed("grep -F 'PrivateTmp=true' /tmp/mcp-unit.txt")
      vm.succeed("grep -F 'RestrictAddressFamilies=' /tmp/mcp-unit.txt")

      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}' http://127.0.0.1:9091/mcp | jq -e '.result.protocolVersion == "2024-11-05" and .result.serverInfo.name == "homelab-mcp-readonly"'""")
      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}' http://127.0.0.1:9091/mcp > /tmp/mcp-tools.json""")
      vm.succeed("""jq -e '(.result.tools | length) == 6 and ([.result.tools[].name] | sort) == [\"get_deployd_health\",\"get_deployd_status\",\"get_service_logs\",\"get_status\",\"list_secret_requests\",\"list_services\"]' /tmp/mcp-tools.json""")

      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"get_status","arguments":{}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-status.json""")
      vm.succeed("jq -e '.result.isError == false and .result.structuredContent.ok == true and .result.structuredContent.deploydEnabled == true and .result.structuredContent.secretRequestCount == 2 and .result.structuredContent.pendingSecretCount == 1' /tmp/mcp-status.json")

      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"list_services","arguments":{}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-services.json""")
      vm.succeed("""jq -e '.result.isError == false and .result.structuredContent.summary.total == 2 and .result.structuredContent.summary.services == 1 and .result.structuredContent.summary.apps == 1 and .result.structuredContent.services[0].upstream == \"http://127.0.0.1:8123\" and .result.structuredContent.services[1].upstream == \"http://127.0.0.1:8088\"' /tmp/mcp-services.json""")

      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":41,"method":"tools/call","params":{"name":"get_service_logs","arguments":{"host":"homelab-mcp.mundus.in","lines":999}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-service-logs.json""")
      vm.succeed("""jq -e '.result.isError == false and .result.structuredContent.ok == true and .result.structuredContent.host == "homelab-mcp.mundus.in" and .result.structuredContent.kind == "app" and .result.structuredContent.access == "lan+vpn" and .result.structuredContent.lines == 200 and (.result.structuredContent.text | type == "string")' /tmp/mcp-service-logs.json""")
      vm.fail("grep -F 'Authorization' /tmp/mcp-service-logs.json")
      vm.fail("grep -F 'Bearer' /tmp/mcp-service-logs.json")
      vm.fail("grep -F '/run/secrets' /tmp/mcp-service-logs.json")
      vm.fail("grep -F '/nix/store' /tmp/mcp-service-logs.json")
      vm.fail("grep -F 'token=abc123' /tmp/mcp-service-logs.json")
      vm.succeed("grep -F '[REDACTED_HEADER]' /tmp/mcp-service-logs.json")
      vm.succeed("grep -F '[REDACTED_BEARER]' /tmp/mcp-service-logs.json")
      vm.succeed("grep -F '[REDACTED_TOKEN]' /tmp/mcp-service-logs.json")
      vm.succeed("grep -F '[REDACTED_SECRET_PATH]' /tmp/mcp-service-logs.json")
      vm.succeed("grep -F '[REDACTED_NIX_STORE_PATH]' /tmp/mcp-service-logs.json")

      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":42,"method":"tools/call","params":{"name":"get_service_logs","arguments":{"host":"unknown.mundus.in","lines":25}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-service-logs-denied.json""")
      vm.succeed("""jq -e '.result.isError == true and .result.structuredContent.error == "service logs not allowed for host" and .result.structuredContent.backendStatus == 400' /tmp/mcp-service-logs-denied.json""")
      vm.fail("grep -F 'Traceback' /tmp/mcp-service-logs-denied.json")
      vm.fail("grep -F '/nix/store' /tmp/mcp-service-logs-denied.json")
      vm.fail("grep -F '/run/secrets' /tmp/mcp-service-logs-denied.json")

      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":43,"method":"tools/call","params":{"name":"get_service_logs","arguments":{"host":"denied.mundus.in","lines":25}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-service-logs-denied-unit.json""")
      vm.succeed("""jq -e '.result.isError == true and .result.structuredContent.error == "service logs unit not allowed" and .result.structuredContent.backendStatus == 400' /tmp/mcp-service-logs-denied-unit.json""")
      vm.fail("grep -F 'Traceback' /tmp/mcp-service-logs-denied-unit.json")
      vm.fail("grep -F '/nix/store' /tmp/mcp-service-logs-denied-unit.json")
      vm.fail("grep -F '/run/secrets' /tmp/mcp-service-logs-denied-unit.json")

      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":44,"method":"tools/call","params":{"name":"get_service_logs","arguments":{"host":"homelab-mcp.mundus.in","lines":"oops"}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-service-logs-invalid-lines.json""")
      vm.succeed("""jq -e '.result.isError == true and .result.structuredContent.error == "lines must be an integer"' /tmp/mcp-service-logs-invalid-lines.json""")

      vm.succeed("""
        jq '.journalctlBin = "/run/current-system/sw/bin/false"' /etc/homelab-control-plane/config.json > /tmp/control-plane-config.json
        mv /tmp/control-plane-config.json /etc/homelab-control-plane/config.json
        systemctl restart homelab-control-plane.service
      """)
      vm.wait_for_unit("homelab-control-plane.service")
      vm.wait_for_open_port(9080)

      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":45,"method":"tools/call","params":{"name":"get_service_logs","arguments":{"host":"homelab-mcp.mundus.in","lines":25}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-service-logs-journalctl-failed.json""")
      vm.succeed("""jq -e '.result.isError == true and .result.structuredContent.ok == false and .result.structuredContent.error == "journalctl failed" and .result.structuredContent.host == "homelab-mcp.mundus.in"' /tmp/mcp-service-logs-journalctl-failed.json""")
      vm.fail("grep -F 'Traceback' /tmp/mcp-service-logs-journalctl-failed.json")
      vm.fail("grep -F '/nix/store' /tmp/mcp-service-logs-journalctl-failed.json")
      vm.fail("grep -F '/run/secrets' /tmp/mcp-service-logs-journalctl-failed.json")

      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"list_secret_requests","arguments":{}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-secrets-all.json""")
      vm.succeed("jq -e '.result.isError == false and .result.structuredContent.summary.total == 2 and .result.structuredContent.summary.pending == 1 and .result.structuredContent.summary.present == 1' /tmp/mcp-secrets-all.json")
      vm.succeed("""jq -e 'all(.result.structuredContent.items[]; has(\"name\") and has(\"app\") and has(\"requestedBy\") and has(\"description\") and has(\"exists\") and (has(\"path\") | not) and (has(\"owner\") | not) and (has(\"group\") | not) and (has(\"mode\") | not) and (has(\"fileName\") | not) and (has(\"restartUnits\") | not))' /tmp/mcp-secrets-all.json""")

      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"list_secret_requests","arguments":{"status":"pending"}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-secrets-pending.json""")
      vm.succeed("""jq -e '.result.isError == false and .result.structuredContent.summary.total == 1 and .result.structuredContent.items[0].name == \"wellness-app-env\" and .result.structuredContent.items[0].exists == false' /tmp/mcp-secrets-pending.json""")

      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"get_deployd_status","arguments":{}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-deployd-status.json""")
      vm.succeed("""jq -e '.result.isError == false and .result.structuredContent.ok == true and (.result.structuredContent.status | type == \"string\") and .result.structuredContent.result.ok == true' /tmp/mcp-deployd-status.json""")

      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":8,"method":"tools/call","params":{"name":"get_deployd_health","arguments":{}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-deployd-health.json""")
      vm.succeed("jq -e '.result.isError == false and .result.structuredContent.ok == true and .result.structuredContent.result.ok == true' /tmp/mcp-deployd-health.json")

      vm.succeed("""
        jq '.controlPlaneBaseUrl = "http://127.0.0.1:9085" | .controlPlaneTokenFile = null' /etc/homelab-mcp-readonly/config.json > /tmp/mcp-config.json
        mv /tmp/mcp-config.json /etc/homelab-mcp-readonly/config.json
        systemctl restart homelab-mcp-readonly.service
      """)
      vm.wait_for_unit("homelab-mcp-readonly.service")
      vm.wait_for_open_port(9091)
      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":81,"method":"tools/call","params":{"name":"get_deployd_status","arguments":{}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-deployd-status-nested.json""")
      vm.succeed("""jq -e '.result.isError == false and .result.structuredContent.ok == true and .result.structuredContent.status == "candidate-pending-confirm" and .result.structuredContent.deploymentId == "dep-nested-123" and .result.structuredContent.result.state.status == "candidate-pending-confirm" and .result.structuredContent.result.state.deploymentId == "dep-nested-123"' /tmp/mcp-deployd-status-nested.json""")

      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"no_such_tool","arguments":{}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-unsupported.json""")
      vm.succeed("""jq -e '.result.isError == true and .result.structuredContent.error == \"unsupported tool\"' /tmp/mcp-unsupported.json""")

      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":10,"method":"tools/call","params":{"name":"list_secret_requests","arguments":["oops"]}}' http://127.0.0.1:9091/mcp > /tmp/mcp-invalid-args.json""")
      vm.succeed("""jq -e '.error.code == -32602 and .error.message == \"invalid params\"' /tmp/mcp-invalid-args.json""")
      vm.fail("grep -F 'Traceback' /tmp/mcp-invalid-args.json")
      vm.fail("grep -F '/nix/store/' /tmp/mcp-invalid-args.json")

      vm.succeed("""
        jq '.controlPlaneBaseUrl = "http://127.0.0.1:9084" | .controlPlaneTokenFile = "/run/mcp-auth-token"' /etc/homelab-mcp-readonly/config.json > /tmp/mcp-config.json
        mv /tmp/mcp-config.json /etc/homelab-mcp-readonly/config.json
        systemctl restart homelab-mcp-readonly.service
      """)
      vm.wait_for_unit("homelab-mcp-readonly.service")
      vm.wait_for_open_port(9091)
      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":11,"method":"tools/call","params":{"name":"get_status","arguments":{}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-auth-ok.json""")
      vm.succeed("""jq -e '.result.isError == false and .result.structuredContent.ok == true and .result.structuredContent.hostname == \"auth-fixture\"' /tmp/mcp-auth-ok.json""")
      vm.succeed("test \"$(cat /run/mcp-auth-backend-count)\" = 1")
      vm.succeed("grep -Fx 'Bearer mcp-test-token' /run/mcp-auth-backend-last-auth")

      vm.succeed("""
        jq '.controlPlaneBaseUrl = "http://127.0.0.1:9084" | .controlPlaneTokenFile = "/run/mcp-missing-token"' /etc/homelab-mcp-readonly/config.json > /tmp/mcp-config.json
        mv /tmp/mcp-config.json /etc/homelab-mcp-readonly/config.json
        systemctl restart homelab-mcp-readonly.service
      """)
      vm.wait_for_unit("homelab-mcp-readonly.service")
      vm.wait_for_open_port(9091)
      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":12,"method":"tools/call","params":{"name":"get_status","arguments":{}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-token-missing.json""")
      vm.succeed("""jq -e '.result.isError == true and .result.structuredContent.error == \"control-plane token unavailable\"' /tmp/mcp-token-missing.json""")
      vm.succeed("test \"$(cat /run/mcp-auth-backend-count)\" = 1")

      vm.succeed("""
        jq '.controlPlaneBaseUrl = "http://127.0.0.1:9084" | .controlPlaneTokenFile = "/run/mcp-empty-token"' /etc/homelab-mcp-readonly/config.json > /tmp/mcp-config.json
        mv /tmp/mcp-config.json /etc/homelab-mcp-readonly/config.json
        systemctl restart homelab-mcp-readonly.service
      """)
      vm.wait_for_unit("homelab-mcp-readonly.service")
      vm.wait_for_open_port(9091)
      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":13,"method":"tools/call","params":{"name":"get_status","arguments":{}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-token-empty.json""")
      vm.succeed("""jq -e '.result.isError == true and .result.structuredContent.error == \"control-plane token unavailable\"' /tmp/mcp-token-empty.json""")
      vm.succeed("test \"$(cat /run/mcp-auth-backend-count)\" = 1")

      vm.succeed("""
        jq '.controlPlaneBaseUrl = "http://127.0.0.1:9084" | .controlPlaneTokenFile = "/run/mcp-unreadable-token"' /etc/homelab-mcp-readonly/config.json > /tmp/mcp-config.json
        mv /tmp/mcp-config.json /etc/homelab-mcp-readonly/config.json
        systemctl restart homelab-mcp-readonly.service
      """)
      vm.wait_for_unit("homelab-mcp-readonly.service")
      vm.wait_for_open_port(9091)
      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":14,"method":"tools/call","params":{"name":"get_status","arguments":{}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-token-unreadable.json""")
      vm.succeed("""jq -e '.result.isError == true and .result.structuredContent.error == \"control-plane token unavailable\"' /tmp/mcp-token-unreadable.json""")
      vm.succeed("test \"$(cat /run/mcp-auth-backend-count)\" = 1")

      vm.succeed("""
        jq '.controlPlaneBaseUrl = "http://127.0.0.1:65530" | .controlPlaneTokenFile = null' /etc/homelab-mcp-readonly/config.json > /tmp/mcp-config.json
        mv /tmp/mcp-config.json /etc/homelab-mcp-readonly/config.json
        systemctl restart homelab-mcp-readonly.service
      """)
      vm.wait_for_unit("homelab-mcp-readonly.service")
      vm.wait_for_open_port(9091)
      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":15,"method":"tools/call","params":{"name":"get_status","arguments":{}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-unavailable.json""")
      vm.succeed("""jq -e '.result.isError == true and .result.structuredContent.error == \"control-plane unavailable\"' /tmp/mcp-unavailable.json""")
      vm.fail("grep -F 'Traceback' /tmp/mcp-unavailable.json")
      vm.fail("grep -F '/nix/store/' /tmp/mcp-unavailable.json")

      vm.succeed("""
        jq '.controlPlaneBaseUrl = "http://127.0.0.1:9082" | .controlPlaneTokenFile = null' /etc/homelab-mcp-readonly/config.json > /tmp/mcp-config.json
        mv /tmp/mcp-config.json /etc/homelab-mcp-readonly/config.json
        systemctl restart homelab-mcp-readonly.service
      """)
      vm.wait_for_unit("homelab-mcp-readonly.service")
      vm.wait_for_open_port(9091)
      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":16,"method":"tools/call","params":{"name":"get_status","arguments":{}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-invalid-json.json""")
      vm.succeed("""jq -e '.result.isError == true and .result.structuredContent.error == \"control-plane returned invalid JSON\"' /tmp/mcp-invalid-json.json""")
      vm.fail("grep -F 'Traceback' /tmp/mcp-invalid-json.json")
      vm.fail("grep -F '/nix/store/' /tmp/mcp-invalid-json.json")

      vm.succeed("""
        jq '.controlPlaneBaseUrl = "http://127.0.0.1:9083" | .controlPlaneTokenFile = null' /etc/homelab-mcp-readonly/config.json > /tmp/mcp-config.json
        mv /tmp/mcp-config.json /etc/homelab-mcp-readonly/config.json
        systemctl restart homelab-mcp-readonly.service
      """)
      vm.wait_for_unit("homelab-mcp-readonly.service")
      vm.wait_for_open_port(9091)
      vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":17,"method":"tools/call","params":{"name":"list_secret_requests","arguments":{}}}' http://127.0.0.1:9091/mcp > /tmp/mcp-redacted-rich.json""")
      vm.succeed("""jq -e '.result.isError == false and .result.structuredContent.items == [{\"name\":\"demo-secret\",\"app\":\"demo-app\",\"requestedBy\":\"demo-instance\",\"description\":\"demo secret\",\"exists\":false}]' /tmp/mcp-redacted-rich.json""")
    '';
  }
