{
  pkgs,
  home-manager-core,
  extensionsPrototypeModule,
  secretsInterfaceModule,
  compatExtensionsModule,
}: let
  nfcMusicProxyPython = pkgs.python3.withPackages (ps: [ps.aiohttp]);
in
  pkgs.testers.runNixOSTest {
    name = "dawnstar-nfc-canary-activation-vm";

    nodes.vm = {
      lib,
      config,
      ...
    }: let
      runHandwrittenProxy = pkgs.writeShellScriptBin "run-nfc-music-proxy-handwritten" ''
        exec ${nfcMusicProxyPython}/bin/python3 ${../source-code/nfc-music-proxy/proxy.py} "$@"
      '';
      legacyStartScript = pkgs.writeShellScript "nfc-music-proxy-start" ''
        set -euo pipefail
        export LISTEN_HOST=127.0.0.1
        export LISTEN_PORT=8090
        export MA_BASE_URL=http://127.0.0.1:28095
        export HEOS_HOST=127.0.0.1
        export HEOS_PORT=21255
        export TAGS_FILE="$STATE_DIRECTORY/tags.json"
        export PROXY_TOKEN_FILE=/run/secrets/nfc-music-proxy-token
        export MA_TOKEN_FILE=/run/secrets/music-assistant-token
        exec ${runHandwrittenProxy}/bin/run-nfc-music-proxy-handwritten
      '';
    in {
      imports = [
        extensionsPrototypeModule
        secretsInterfaceModule
        ({lib, ...}: {
          imports = [
            (lib.mkAliasOptionModule ["homelab" "extension" "firewallRequests"] ["homelab" "aiFirewall"])
            (lib.mkAliasOptionModule ["homelab" "core" "network" "firewall"] ["homelab" "firewall"])
            (lib.mkAliasOptionModule ["homelab" "core" "secrets" "requests"] ["homelab" "aiSecrets" "requests"])
          ];
        })
        compatExtensionsModule
        ../hosts/dawnstar/migrations/extensions-canary.nix
        { _module.args.home-manager-core = home-manager-core; }
        ({lib, ...}: {
          options.homelab.aiFirewall.lanTcpPorts = lib.mkOption {
            type = lib.types.listOf lib.types.int;
            default = [];
          };
          options.homelab.aiFirewall.vpnTcpPorts = lib.mkOption {
            type = lib.types.listOf lib.types.int;
            default = [];
          };
          options.homelab.firewall.extraLanTcpPorts = lib.mkOption {
            type = lib.types.listOf lib.types.int;
            default = [];
          };
          options.homelab.firewall.extraVpnTcpPorts = lib.mkOption {
            type = lib.types.listOf lib.types.int;
            default = [];
          };
          options.homelab.firewall.extraUpstreamTcpPorts = lib.mkOption {
            type = lib.types.listOf lib.types.int;
            default = [];
          };
          options.sops.secrets = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
          options.homelab.services.enable = lib.mkOption {
            type = lib.types.bool;
            default = false;
          };
          options.homelab.services.integrations.proxy.enable = lib.mkOption {
            type = lib.types.bool;
            default = false;
          };
          options.homelab.services.integrations.serviceRegistry.enable = lib.mkOption {
            type = lib.types.bool;
            default = false;
          };
          options.homelab.services.apps = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
          options.homelab.backups.items = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = {};
          };
        })
      ];

      networking.hostName = "dawnstar-test";
      system.stateVersion = "25.05";
      environment.systemPackages = [pkgs.bash pkgs.curl pkgs.jq runHandwrittenProxy];

      environment.etc."dawnstar-nfc-canary-debug.json".text = builtins.toJSON {
        canaryApp = config.homelab.services.apps."nfc-player-canary.mundus.in";
        canarySecret = config.homelab.aiSecrets.requests."nfc-music-proxy-canary-token";
        maSecret = config.homelab.aiSecrets.requests."music-assistant-token";
        healthChecks = config.homelab.extensionsPrototype.loweredHealthChecks;
        legacyExecStart = config.systemd.services.nfc-music-proxy.serviceConfig.ExecStart;
        legacyExecScript = builtins.readFile legacyStartScript;
        canaryExecStart = config.systemd.services."extension-nfc-music-proxy-canary-app".serviceConfig.ExecStart;
        canaryLoadCredential = config.systemd.services."extension-nfc-music-proxy-canary-app".serviceConfig.LoadCredential;
      };

      system.activationScripts.nfc-secret-fixtures = ''
        mkdir -p /run/secrets
        printf 'legacy-proxy-token\n' > /run/secrets/nfc-music-proxy-token
        printf 'canary-proxy-token\n' > /run/secrets/nfc-music-proxy-canary-token
        printf 'music-assistant-token\n' > /run/secrets/music-assistant-token
        chmod 0400 /run/secrets/nfc-music-proxy-token /run/secrets/nfc-music-proxy-canary-token /run/secrets/music-assistant-token
      '';

      systemd.services.nfc-music-proxy = {
        description = "Legacy handwritten NFC Music Proxy";
        wantedBy = ["multi-user.target"];
        after = ["network-online.target"];
        wants = ["network-online.target"];
        serviceConfig = {
          StateDirectory = "nfc-music-proxy";
          ExecStart = toString legacyStartScript;
          Restart = "always";
        };
      };
    };

    testScript = ''
      start_all()

      vm.wait_for_unit("multi-user.target")
      vm.wait_for_unit("nfc-music-proxy.service")
      vm.wait_for_unit("extension-nfc-music-proxy-canary-app.service")
      vm.wait_for_open_port(8090)
      vm.wait_for_open_port(18090)

      vm.succeed("curl -fsS -H 'X-Proxy-Token: legacy-proxy-token' http://127.0.0.1:8090/health | jq -e '.tags == 0 and .ma_ok == false'")
      vm.succeed("curl -fsS -H 'X-Proxy-Token: canary-proxy-token' http://127.0.0.1:18090/health | jq -e '.tags == 0 and .ma_ok == false'")
      vm.fail("curl --max-time 2 -fsS http://127.0.0.1:18090/tags")
      vm.succeed("curl -fsS -H 'X-Proxy-Token: canary-proxy-token' http://127.0.0.1:18090/tags | jq -e '. == {}'")

      vm.succeed("jq -e '.legacyExecScript | contains(\"/run/secrets/nfc-music-proxy-token\") and contains(\"LISTEN_PORT=8090\")' /etc/dawnstar-nfc-canary-debug.json")
      vm.succeed("jq -e '.canaryLoadCredential == [\"proxy-token:/run/secrets/nfc-music-proxy-canary-token\", \"music-assistant-token:/run/secrets/music-assistant-token\"]' /etc/dawnstar-nfc-canary-debug.json")
      vm.succeed("jq -e '.canaryExecStart | contains(\"run-nfc-music-proxy-real-canary\") and contains(\"PROXY_TOKEN_FILE=\\\"$CREDENTIALS_DIRECTORY/proxy-token\\\"\") and contains(\"MA_TOKEN_FILE=\\\"$CREDENTIALS_DIRECTORY/music-assistant-token\\\"\") and (contains(\"canary-proxy-token\") | not) and (contains(\"music-assistant-token\\n\") | not)' /etc/dawnstar-nfc-canary-debug.json")

      vm.succeed("jq -e '.canaryApp.upstream == \"http://127.0.0.1:18090\" and .canaryApp.access == \"lan\"' /etc/dawnstar-nfc-canary-debug.json")
      vm.succeed("jq -e '.canarySecret.path == \"/run/secrets/nfc-music-proxy-canary-token\" and .canarySecret.requestedBy == \"nfc-music-proxy-canary\" and .canarySecret.restartUnits == [\"extension-nfc-music-proxy-canary-app.service\"]' /etc/dawnstar-nfc-canary-debug.json")
      vm.succeed("jq -e '.maSecret.path == \"/run/secrets/music-assistant-token\" and .maSecret.restartUnits == [\"extension-nfc-music-proxy-canary-app.service\"]' /etc/dawnstar-nfc-canary-debug.json")
      vm.succeed("jq -e '.healthChecks == [{\"type\":\"http\",\"service\":\"app\",\"unit\":\"extension-nfc-music-proxy-canary-app.service\",\"portName\":\"http\",\"path\":\"/health\",\"expect\":200,\"url\":\"http://127.0.0.1:18090/health\",\"port\":18090}]' /etc/dawnstar-nfc-canary-debug.json")
    '';
  }
