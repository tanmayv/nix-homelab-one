{pkgs, orchestrationModule}:
  pkgs.testers.runNixOSTest {
    name = "deployd-local-health-failure";

    nodes.vm = {
      ...
    }: {
      imports = [
        ../hosts/deployd-vm
        orchestrationModule
      ];
    };

    testScript = ''
      start_all()

      vm.wait_for_unit("multi-user.target")
      vm.wait_for_unit("homelab-deployd.service")
      vm.wait_for_unit("nginx.service")
      vm.wait_for_open_port(80)

      vm.succeed("""
        rm -f /tmp/fake-nixos-rebuild.log /tmp/fake-healthcheck.log /tmp/rollback-fixture-ran

        install -d /tmp/system-1-link/bin
        printf '#!/bin/sh\necho ran > /tmp/rollback-fixture-ran\nexit 0\n' > /tmp/system-1-link/bin/switch-to-configuration
        chmod +x /tmp/system-1-link/bin/switch-to-configuration
        ln -sfn /tmp/system-1-link /nix/var/nix/profiles/system

        printf '%s\n' \
          '#!/bin/sh' \
          'echo "$@" >> /tmp/fake-nixos-rebuild.log' \
          'case "$1" in' \
          '  build|test|switch) exit 0 ;;' \
          '  *) exit 64 ;;' \
          'esac' \
          > /tmp/fake-nixos-rebuild
        chmod +x /tmp/fake-nixos-rebuild

        printf '%s\n' \
          '#!/bin/sh' \
          'echo "$@" >> /tmp/fake-healthcheck.log' \
          'cat <<"EOF"' \
          '{"ok":false,"profiles":["base","ingress"],"checks":[{"name":"fixture-health","ok":false,"reason":"injected-failure"}]}' \
          'EOF' \
          'exit 1' \
          > /tmp/fake-healthcheck
        chmod +x /tmp/fake-healthcheck

        jq '.commands.nixosRebuild = "/tmp/fake-nixos-rebuild" | .commands.healthcheck = "/tmp/fake-healthcheck"' /etc/homelab-deployd/config.json > /tmp/deployd-config.json
        mv /tmp/deployd-config.json /etc/homelab-deployd/config.json

        install -d /tmp/nix-homelab-config
        printf '{\n  description = "deployd local health failure fixture";\n}\n' > /tmp/nix-homelab-config/flake.nix
      """)

      vm.succeed("""
        homelab-deployd request \
          --action deploy \
          --params '{"flake":"/tmp/nix-homelab-config","host":"deployd-vm","timeout":"30s","healthProfiles":["base","ingress"]}' \
          > /tmp/deploy.json
      """)
      vm.log(vm.succeed("cat /tmp/deploy.json"))
      vm.succeed("jq -e '.ok == false and .error == \"local health checks failed; rollback triggered\" and .health.ok == false and .rollbackResult.ok == true and .rollbackResult.payload.status == \"rolled_back\" and .rollbackResult.payload.rollbackReason == \"local-healthcheck-failed\"' /tmp/deploy.json")
      vm.succeed("grep -Fx 'build --flake /tmp/nix-homelab-config#deployd-vm' /tmp/fake-nixos-rebuild.log")
      vm.succeed("grep -Fx 'test --flake /tmp/nix-homelab-config#deployd-vm' /tmp/fake-nixos-rebuild.log")
      vm.succeed("test $(wc -l < /tmp/fake-healthcheck.log) -eq 3")

      vm.wait_until_succeeds("homelab-deployd request --action status | jq -e '.state.status == \"rolled_back\" and .state.rollbackReason == \"local-healthcheck-failed\"'", timeout=30)
      vm.succeed("test -f /tmp/rollback-fixture-ran")
      vm.succeed("homelab-deployd request --action status | jq -e '.state.deploymentId == null and .state.candidateGeneration == null and .state.candidatePath == null and .state.rollbackDeadline == null and .state.rollbackUnit == null and .state.lastHealthReport.ok == false'" )
      vm.succeed("""
        dep_id=$(jq -r .deploymentId /tmp/deploy.json)
        jq -e --arg dep_id "$dep_id" '.deploymentId == $dep_id and .status == "rolled_back" and .rollbackReason == "local-healthcheck-failed" and .lastHealthReport.ok == false and .lastHealthReport.attempt == 3 and .lastHealthReport.attempts == 3' /var/lib/homelab-deployd/deployments/"$dep_id".json
      """)
    '';
  }
