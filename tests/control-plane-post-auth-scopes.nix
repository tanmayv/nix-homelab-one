{
  pkgs,
  orchestrationModule,
}:
pkgs.testers.runNixOSTest {
  name = "control-plane-post-auth-scopes";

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
      printf '{}\n' > /tmp/user-managed.nix
      jq '.authTokens = {
        "config-token": {"scopes": ["config:write:core"]},
        "deploy-request-token": {"scopes": ["deploy:request"]},
        "deploy-confirm-token": {"scopes": ["deploy:confirm"]},
        "rollback-token": {"scopes": ["rollback:request"]},
        "secrets-token": {"scopes": ["secrets:write", "inventory:read"]}
      } | .userManagedFile = "/tmp/user-managed.nix"' /etc/homelab-control-plane/config.json > /tmp/control-plane-config.json
      mv /tmp/control-plane-config.json /etc/homelab-control-plane/config.json
      systemctl restart homelab-control-plane.service
    """)

    vm.wait_for_unit("homelab-control-plane.service")
    vm.wait_for_open_port(9080)

    vm.succeed("test \"$(curl -sS -o /tmp/domain-missing.json -w '%{http_code}' -X POST -H 'Content-Type: application/json' -d '{\"domain\":\"mundus.in\"}' http://127.0.0.1:9080/api/config/domain)\" = 401")
    vm.succeed("jq -e '.ok == false and .error == \"missing bearer token\"' /tmp/domain-missing.json")
    vm.succeed("test \"$(curl -sS -o /tmp/domain-forbidden.json -w '%{http_code}' -X POST -H 'Authorization: Bearer deploy-request-token' -H 'Content-Type: application/json' -d '{\"domain\":\"mundus.in\"}' http://127.0.0.1:9080/api/config/domain)\" = 403")
    vm.succeed("jq -e '.ok == false and .requiredScope == \"config:write:core\"' /tmp/domain-forbidden.json")
    vm.succeed("curl -sS -X POST -H 'Authorization: Bearer config-token' -H 'Content-Type: application/json' -d '{\"domain\":\"mundus.in\"}' http://127.0.0.1:9080/api/config/domain | jq -e '.ok == true and .domain == \"mundus.in\" and .source == \"network.domain.base\"'")
    vm.succeed("${pkgs.nix}/bin/nix eval --json --impure --expr 'import /tmp/user-managed.nix' | jq -e '.[\"deployd-vm\"].network.domain.base == \"mundus.in\" and (.[\"deployd-vm\"] | has(\"domain\") | not)'")

    vm.succeed("test \"$(curl -sS -o /tmp/deploy-forbidden.json -w '%{http_code}' -X POST -H 'Authorization: Bearer config-token' -H 'Content-Type: application/json' -d '{\"flake\":\"/nope\"}' http://127.0.0.1:9080/api/deployd/deploy)\" = 403")
    vm.succeed("jq -e '.ok == false and .requiredScope == \"deploy:request\"' /tmp/deploy-forbidden.json")
    vm.succeed("curl -sS -X POST -H 'Authorization: Bearer deploy-request-token' -H 'Content-Type: application/json' -d '{\"flake\":\"/nope\"}' http://127.0.0.1:9080/api/deployd/deploy | jq -e '.ok == false and .error == \"flake path is not allowed\"'")

    vm.succeed("test \"$(curl -sS -o /tmp/confirm-forbidden.json -w '%{http_code}' -X POST -H 'Authorization: Bearer rollback-token' -H 'Content-Type: application/json' -d '{\"deploymentId\":\"fake\"}' http://127.0.0.1:9080/api/deployd/confirm)\" = 403")
    vm.succeed("jq -e '.ok == false and .requiredScope == \"deploy:confirm\"' /tmp/confirm-forbidden.json")
    vm.succeed("curl -sS -X POST -H 'Authorization: Bearer deploy-confirm-token' -H 'Content-Type: application/json' -d '{\"deploymentId\":\"fake\"}' http://127.0.0.1:9080/api/deployd/confirm | jq -e '.ok == false and .error == \"no matching active deployment to confirm\"'")

    vm.succeed("test \"$(curl -sS -o /tmp/rollback-forbidden.json -w '%{http_code}' -X POST -H 'Authorization: Bearer deploy-confirm-token' -H 'Content-Type: application/json' -d '{\"deploymentId\":\"fake\"}' http://127.0.0.1:9080/api/deployd/rollback)\" = 403")
    vm.succeed("jq -e '.ok == false and .requiredScope == \"rollback:request\"' /tmp/rollback-forbidden.json")
    vm.succeed("curl -sS -X POST -H 'Authorization: Bearer rollback-token' -H 'Content-Type: application/json' -d '{\"deploymentId\":\"fake\"}' http://127.0.0.1:9080/api/deployd/rollback | jq -e '.ok == true and .message == \"no active matching deployment\"'")

    vm.succeed("test \"$(curl -sS -o /tmp/secret-forbidden.json -w '%{http_code}' -X POST -H 'Authorization: Bearer config-token' -H 'Content-Type: application/json' -d '{\"secretName\":\"wellness-app-env\",\"value\":\"super-secret-value\"}' http://127.0.0.1:9080/api/secrets/fulfill)\" = 403")
    vm.succeed("jq -e '.ok == false and .requiredScope == \"secrets:write\"' /tmp/secret-forbidden.json")
    vm.succeed("""curl -sS -X POST -H 'Authorization: Bearer secrets-token' -H 'Content-Type: application/json' -d '{\"secretName\":\"wellness-app-env\",\"value\":\"super-secret-value\"}' http://127.0.0.1:9080/api/secrets/fulfill | tee /tmp/secret-fulfill.json | jq -e '.ok == true and .secretName == \"wellness-app-env\" and .exists == true and .pendingSecretCount == 0 and (has("value") | not)'""")
    vm.succeed("grep -Fx 'super-secret-value' /tmp/fake-secret-state/wellness-app-env.value")
    vm.succeed("curl -sS -H 'Authorization: Bearer secrets-token' http://127.0.0.1:9080/api/secrets/inventory | jq -e '.ok == true and .inventory[\"wellness-app-env\"].exists == true and (.inventory[\"wellness-app-env\"] | has(\"path\") | not) and (.inventory[\"wellness-app-env\"] | has(\"restartUnits\") | not) and (.inventory[\"wellness-app-env\"] | has(\"owner\") | not) and (.inventory[\"wellness-app-env\"] | has(\"group\") | not) and (.inventory[\"wellness-app-env\"] | has(\"mode\") | not) and (.inventory[\"wellness-app-env\"] | has(\"fileName\") | not)'")
    vm.succeed("curl -sS -H 'Authorization: Bearer secrets-token' http://127.0.0.1:9080/api/secrets/pending | jq -e '.ok == true and .pending == []'")

    vm.succeed("rm -f /tmp/fake-ai-secrets/extension-wellness-main.yaml")
    vm.succeed("test -f /run/secrets/wellness-app-env")
    vm.succeed("systemctl restart homelab-control-plane.service")
    vm.wait_for_unit("homelab-control-plane.service")
    vm.wait_for_open_port(9080)
    vm.succeed("curl -sS -H 'Authorization: Bearer secrets-token' http://127.0.0.1:9080/api/status | jq -e '.ok == true and .pendingSecretCount == 0 and .secretRequestCount == 2'")
    vm.succeed("curl -sS -H 'Authorization: Bearer secrets-token' http://127.0.0.1:9080/api/secrets/inventory | jq -e '.ok == true and .inventory[\"wellness-app-env\"].exists == true'")
    vm.succeed("curl -sS -H 'Authorization: Bearer secrets-token' http://127.0.0.1:9080/api/secrets/pending | jq -e '.ok == true and .pending == []'")
  '';
}
