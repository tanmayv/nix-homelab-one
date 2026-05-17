{pkgs, extensionsPrototypeModule}:
  let
    siteDir = pkgs.runCommand "wellness-prototype-site" {} ''
      mkdir -p $out
      cat > $out/index.html <<'EOF'
      <!doctype html>
      <html><body><h1>wellness prototype ok</h1></body></html>
      EOF
    '';
    serverScript = pkgs.writeShellScriptBin "wellness-prototype-server" ''
      cd ${siteDir}
      exec ${pkgs.python3}/bin/python3 -m http.server 18081 --bind 127.0.0.1
    '';
    serverScriptPath = builtins.unsafeDiscardStringContext "${serverScript}/bin/wellness-prototype-server";
    irFile = pkgs.writeText "wellness-prototype-ir.json" (builtins.toJSON {
      apiVersion = "extension-ir/v1alpha1";
      kind = "ExtensionIR";
      instanceId = "wellness-main";
      services = [
        {
          name = "app";
          runtime = {
            type = "package-command";
            command = [serverScriptPath];
          };
        }
      ];
    });
  in pkgs.testers.runNixOSTest {
    name = "extensions-prototype-wellness";

    nodes.vm = {
      ...
    }: {
      imports = [extensionsPrototypeModule];

      networking.hostName = "prototype-vm";
      system.stateVersion = "25.05";
      environment.systemPackages = [serverScript];

      homelab.extensionsPrototype = {
        enable = true;
        inherit irFile;
      };
    };

    testScript = ''
      start_all()

      vm.wait_for_unit("multi-user.target")
      vm.wait_for_unit("extension-wellness-main-app.service")
      vm.wait_for_open_port(18081)
      vm.succeed("curl -fsS http://127.0.0.1:18081/ | grep -F 'wellness prototype ok'")
    '';
  }
