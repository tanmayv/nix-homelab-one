{
  pkgs,
  orchestrationModule,
}:
pkgs.testers.runNixOSTest {
  name = "control-plane-network-overlay-api";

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
      printf '%s\n' '{' '  deployd-vm = {' '    domain = "legacy.example.test";' '    ssh.root.authorizedKeys = [];' '  };' '}' > /tmp/user-managed.nix

      jq '.authTokens = {
        "inventory-token": {"scopes": ["inventory:read"]},
        "config-token": {"scopes": ["config:write:core", "inventory:read"]}
      } | .userManagedFile = "/tmp/user-managed.nix"' /etc/homelab-control-plane/config.json > /tmp/control-plane-config.json
      mv /tmp/control-plane-config.json /etc/homelab-control-plane/config.json
      systemctl restart homelab-control-plane.service
    """)

    vm.wait_for_unit("homelab-control-plane.service")
    vm.wait_for_open_port(9080)

    vm.succeed("${pkgs.nix}/bin/nix eval --json --impure --expr 'import /tmp/user-managed.nix' > /tmp/initial-user-managed.json")
    vm.succeed("jq -e '.[\"deployd-vm\"].domain == \"legacy.example.test\"' /tmp/initial-user-managed.json")

    vm.succeed("curl -sS -H 'Authorization: Bearer inventory-token' http://127.0.0.1:9080/api/config/network > /tmp/network-initial.json")
    vm.succeed("jq -e '.ok == true' /tmp/network-initial.json")
    vm.succeed("jq -e '.effectiveDomain == \"legacy.example.test\" and .legacyDomain == \"legacy.example.test\"' /tmp/network-initial.json")
    vm.succeed("jq -e '.network.domain.base == null and .network.acme.email == null and .network.cloudflare.zone == null' /tmp/network-initial.json")
    vm.succeed("jq -e '.reservedFields == [\"cloudflared.enable\",\"cloudflared.tunnelName\",\"cloudflared.tokenSecretRequest\"] and .deployRequired == true' /tmp/network-initial.json")
    vm.succeed("curl -sS -H 'Authorization: Bearer inventory-token' http://127.0.0.1:9080/api/config/domain | jq -e '.ok == true and .domain == \"legacy.example.test\" and .source == \"domain\"'")
    vm.succeed("curl -sS -H 'Authorization: Bearer inventory-token' http://127.0.0.1:9080/api/user-managed | jq -e '.ok == true and .domain == \"legacy.example.test\" and .legacyDomain == \"legacy.example.test\" and .network.domain.base == null'")

    vm.succeed("test \"$(curl -sS -o /tmp/network-invalid-domain.json -w '%{http_code}' -X POST -H 'Authorization: Bearer config-token' -H 'Content-Type: application/json' -d '{\"domain\":{\"base\":\"bad domain\"}}' http://127.0.0.1:9080/api/config/network)\" = 400")
    vm.succeed("jq -e '.ok == false and .error == \"invalid domain\"' /tmp/network-invalid-domain.json")

    vm.succeed("test \"$(curl -sS -o /tmp/network-invalid-email.json -w '%{http_code}' -X POST -H 'Authorization: Bearer config-token' -H 'Content-Type: application/json' -d '{\"acme\":{\"email\":\"not-an-email\"}}' http://127.0.0.1:9080/api/config/network)\" = 400")
    vm.succeed("jq -e '.ok == false and .error == \"invalid email\"' /tmp/network-invalid-email.json")

    vm.succeed("test \"$(curl -sS -o /tmp/network-invalid-dns.json -w '%{http_code}' -X POST -H 'Authorization: Bearer config-token' -H 'Content-Type: application/json' -d '{\"dns\":{\"upstreamServers\":[\"http://bad\"]}}' http://127.0.0.1:9080/api/config/network)\" = 400")
    vm.succeed("jq -e '.ok == false and .error == \"invalid dns upstream server\"' /tmp/network-invalid-dns.json")

    vm.succeed("test \"$(curl -sS -o /tmp/network-invalid-address.json -w '%{http_code}' -X POST -H 'Authorization: Bearer config-token' -H 'Content-Type: application/json' -d '{\"cloudflare\":{\"publicDnsAddress\":\"999.1.1.1\"}}' http://127.0.0.1:9080/api/config/network)\" = 400")
    vm.succeed("jq -e '.ok == false and .error == \"invalid public dns address\"' /tmp/network-invalid-address.json")

    vm.succeed("test \"$(curl -sS -o /tmp/network-invalid-proxied.json -w '%{http_code}' -X POST -H 'Authorization: Bearer config-token' -H 'Content-Type: application/json' -d '{\"cloudflare\":{\"publicProxied\":\"yes\"}}' http://127.0.0.1:9080/api/config/network)\" = 400")
    vm.succeed("jq -e '.ok == false and .error == \"cloudflare.publicProxied must be a boolean or null\"' /tmp/network-invalid-proxied.json")

    vm.succeed("test \"$(curl -sS -o /tmp/network-invalid-cloudflared.json -w '%{http_code}' -X POST -H 'Authorization: Bearer config-token' -H 'Content-Type: application/json' -d '{\"cloudflared\":{\"enable\":\"yes\"}}' http://127.0.0.1:9080/api/config/network)\" = 400")
    vm.succeed("jq -e '.ok == false and .error == \"cloudflared.enable must be a boolean or null\"' /tmp/network-invalid-cloudflared.json")

    vm.succeed("""curl -sS -X POST -H 'Authorization: Bearer config-token' -H 'Content-Type: application/json' -d '{
      \"domain\": {\"base\": \"overlay.example.test\"},
      \"acme\": {\"email\": \"ops@example.test\"},
      \"dns\": {\"upstreamServers\": [\"1.1.1.1\", \"dns.google\"]},
      \"cloudflare\": {\"zone\": \"example.test\", \"publicDnsAddress\": \"203.0.113.10\", \"publicProxied\": false},
      \"cloudflared\": {\"enable\": true, \"tunnelName\": \"demo-tunnel\", \"tokenSecretRequest\": true}
    }' http://127.0.0.1:9080/api/config/network | tee /tmp/network-valid.json | jq -e '.ok == true and .effectiveDomain == \"overlay.example.test\" and .network.domain.base == \"overlay.example.test\" and .network.acme.email == \"ops@example.test\" and .network.dns.upstreamServers == [\"1.1.1.1\",\"dns.google\"] and .network.cloudflare.zone == \"example.test\" and .network.cloudflare.publicDnsAddress == \"203.0.113.10\" and .network.cloudflare.publicProxied == false and .network.cloudflared.enable == true and .network.cloudflared.tunnelName == \"demo-tunnel\" and .network.cloudflared.tokenSecretRequest == true and .deployRequired == true and .file == \"/tmp/user-managed.nix\"'""")

    vm.succeed("${pkgs.nix}/bin/nix eval --json --impure --expr 'import /tmp/user-managed.nix' | jq -e '.[\"deployd-vm\"].network.domain.base == \"overlay.example.test\" and .[\"deployd-vm\"].network.acme.email == \"ops@example.test\" and .[\"deployd-vm\"].network.dns.upstreamServers == [\"1.1.1.1\",\"dns.google\"] and .[\"deployd-vm\"].network.cloudflare.zone == \"example.test\" and .[\"deployd-vm\"].network.cloudflare.publicDnsAddress == \"203.0.113.10\" and .[\"deployd-vm\"].network.cloudflare.publicProxied == false and .[\"deployd-vm\"].network.cloudflared.enable == true and .[\"deployd-vm\"].network.cloudflared.tunnelName == \"demo-tunnel\" and .[\"deployd-vm\"].network.cloudflared.tokenSecretRequest == true and (.[\"deployd-vm\"] | has(\"domain\") | not)'")

    vm.succeed("curl -sS -H 'Authorization: Bearer inventory-token' http://127.0.0.1:9080/api/config/network | jq -e '.ok == true and .effectiveDomain == \"overlay.example.test\" and .legacyDomain == null and .network.domain.base == \"overlay.example.test\" and .network.cloudflared.enable == true and .network.cloudflared.tunnelName == \"demo-tunnel\" and .network.cloudflared.tokenSecretRequest == true'")
    vm.succeed("curl -sS -H 'Authorization: Bearer inventory-token' http://127.0.0.1:9080/api/config/domain | jq -e '.ok == true and .domain == \"overlay.example.test\" and .source == \"network.domain.base\"'")

    vm.succeed("curl -sS -X POST -H 'Authorization: Bearer config-token' -H 'Content-Type: application/json' -d '{\"domain\":\"sugar.example.test\"}' http://127.0.0.1:9080/api/config/domain | jq -e '.ok == true and .domain == \"sugar.example.test\" and .source == \"network.domain.base\"'")
    vm.succeed("${pkgs.nix}/bin/nix eval --json --impure --expr 'import /tmp/user-managed.nix' | jq -e '.[\"deployd-vm\"].network.domain.base == \"sugar.example.test\" and (.[\"deployd-vm\"] | has(\"domain\") | not)'")
    vm.succeed("curl -sS -H 'Authorization: Bearer inventory-token' http://127.0.0.1:9080/api/config/network | jq -e '.ok == true and .effectiveDomain == \"sugar.example.test\" and .network.domain.base == \"sugar.example.test\" and .network.acme.email == \"ops@example.test\"'")
  '';
}
