{pkgs, orchestrationModule}:
  pkgs.testers.runNixOSTest {
    name = "deployd-rollback-state";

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
        rm -f /tmp/rollback-fixture-ran
        install -d /tmp/deployd-stable-fixture/bin
        printf '#!/bin/sh\necho setting up /etc...\necho switch warning >&2\necho ran >> /tmp/rollback-fixture-ran\nexit 0\n' > /tmp/deployd-stable-fixture/bin/switch-to-configuration
        chmod +x /tmp/deployd-stable-fixture/bin/switch-to-configuration

        jq '
          .status = "awaiting_confirmation"
          | .stablePath = "/tmp/deployd-stable-fixture"
          | .deploymentId = "test-confirm-timeout"
          | .rollbackDeadline = "2099-01-01T00:00:00Z"
          | .rollbackUnit = "homelab-rollback-test"
          | .candidateGeneration = ((.stableGeneration // 1) + 1)
          | .candidatePath = "/tmp/deployd-candidate-fixture"
          | .lastHealthReport = {"ok": true, "checks": []}
        ' /var/lib/homelab-deployd/state.json > /tmp/deployd-state.json
        mv /tmp/deployd-state.json /var/lib/homelab-deployd/state.json
      """)

      vm.succeed("homelab-rollback-helper --config /etc/homelab-deployd/config.json --deployment-id test-confirm-timeout --reason confirmation-timeout > /tmp/rollback.json")
      vm.log(vm.succeed("cat /tmp/rollback.json"))
      vm.succeed("jq -e '.ok == true and .status == \"rolled_back\" and .rollbackReason == \"confirmation-timeout\"' /tmp/rollback.json")
      vm.fail("grep -F 'setting up /etc' /tmp/rollback.json")
      vm.fail("grep -F 'switch warning' /tmp/rollback.json")
      vm.succeed("test -f /tmp/rollback-fixture-ran")

      vm.wait_for_unit("homelab-deployd.service")
      vm.succeed("jq -e '.status == \"rolled_back\"' /var/lib/homelab-deployd/state.json")
      vm.succeed("jq -e '.rollbackReason == \"confirmation-timeout\"' /var/lib/homelab-deployd/state.json")
      vm.succeed("jq -e '.deploymentId == null and .candidateGeneration == null and .candidatePath == null and .rollbackDeadline == null and .rollbackUnit == null and .lastError == null' /var/lib/homelab-deployd/state.json")
      vm.succeed("jq -e '.rolledBackAt | type == \"string\"' /var/lib/homelab-deployd/state.json")

      vm.succeed("jq -e '.status == \"rolled_back\" and .rollbackReason == \"confirmation-timeout\" and .deploymentId == \"test-confirm-timeout\" and .stablePath == \"/tmp/deployd-stable-fixture\" and .rolledBackTo == \"/tmp/deployd-stable-fixture\"' /var/lib/homelab-deployd/deployments/test-confirm-timeout.json")
      vm.succeed("jq -e '.lastHealthReport.ok == true' /var/lib/homelab-deployd/deployments/test-confirm-timeout.json")

      vm.succeed("""
        printf '#!/bin/sh\necho setting up /etc...\necho switch warning >&2\nrm -f /run/homelab-deployd.sock\necho ran >> /tmp/rollback-fixture-ran\nexit 0\n' > /tmp/deployd-stable-fixture/bin/switch-to-configuration
        chmod +x /tmp/deployd-stable-fixture/bin/switch-to-configuration

        jq '
          .status = "awaiting_confirmation"
          | .stablePath = "/tmp/deployd-stable-fixture"
          | .deploymentId = "test-manual-rollback"
          | .rollbackDeadline = "2099-01-01T00:00:00Z"
          | .rollbackUnit = "homelab-rollback-test"
          | .candidateGeneration = ((.stableGeneration // 1) + 1)
          | .candidatePath = "/tmp/deployd-candidate-fixture"
          | .lastHealthReport = {"ok": true, "checks": []}
        ' /var/lib/homelab-deployd/state.json > /tmp/deployd-state.json
        mv /tmp/deployd-state.json /var/lib/homelab-deployd/state.json
      """)
      vm.succeed("homelab-deployd request --action rollback --params '{\"deploymentId\":\"test-manual-rollback\",\"reason\":\"manual-test\"}' > /tmp/rollback-request.json")
      vm.log(vm.succeed("cat /tmp/rollback-request.json"))
      vm.succeed("jq -e '.ok == true and .status == \"rolled_back\" and .rollbackReason == \"manual-test\" and .deploymentId == \"test-manual-rollback\"' /tmp/rollback-request.json")
      vm.fail("grep -F 'setting up /etc' /tmp/rollback-request.json")
      vm.fail("grep -F 'switch warning' /tmp/rollback-request.json")
      vm.wait_until_succeeds("test -S /run/homelab-deployd.sock && homelab-deployd request --action status | jq -e '.ok == true and .state.status == \"rolled_back\" and .state.deploymentId == null and .state.rollbackReason == \"manual-test\"'", timeout=30)

    '';
  }
