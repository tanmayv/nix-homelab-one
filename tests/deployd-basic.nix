{pkgs, orchestrationModule}:
  pkgs.testers.runNixOSTest {
    name = "deployd-basic";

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
      vm.wait_for_unit("homelab-control-plane.service")
      vm.wait_for_unit("nginx.service")
      vm.wait_for_open_port(80)
      vm.wait_for_open_port(9080)

      vm.succeed("curl -fsS http://127.0.0.1/ | grep -F 'deployd vm ok'")
      vm.succeed("homelab-deployd request --action status | jq -e '.ok == true'")
      vm.succeed("homelab-deployd list-generations | jq -e '.ok == true'")
      vm.succeed("homelab-deployd request --action healthcheck --params '{\"healthProfiles\":[\"base\",\"ingress\"]}' | jq -e '.ok == true'")
      vm.succeed("curl -fsS http://127.0.0.1:9080/api/status | jq -e '.ok == true and .deploydEnabled == true'")
      vm.succeed("curl -fsS http://127.0.0.1:9080/api/deployd/status | jq -e '.ok == true'")
      vm.succeed("curl -fsS 'http://127.0.0.1:9080/api/logs?unit=homelab-deployd.service&lines=20' | jq -e '.ok == true and .unit == \"homelab-deployd.service\"'")
      vm.succeed("curl -sS 'http://127.0.0.1:9080/api/logs?unit=sshd.service&lines=20' | jq -e '.ok == false and .error == \"unit not allowed\"'")
      vm.succeed("test -S /run/homelab-deployd.sock")
      vm.succeed("test -f /var/lib/homelab-deployd/state.json")
      vm.succeed("jq -e '.status | type == \"string\"' /var/lib/homelab-deployd/state.json")
    '';
  }
