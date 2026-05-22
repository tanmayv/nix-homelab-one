{
  pkgs,
  orchestrationModule,
  mcpExtensionsModule,
}:
pkgs.testers.runNixOSTest {
  name = "mcp-extension-write-api";

  nodes.vm = {...}: {
    imports = [
      ../hosts/deployd-vm
      orchestrationModule
      mcpExtensionsModule
    ];

    homelab.core.mcp.extensions.enable = true;
  };

  testScript = ''
    start_all()

    vm.wait_for_unit("multi-user.target")
    vm.wait_for_unit("homelab-control-plane.service")
    vm.wait_for_unit("homelab-mcp-extensions.service")
    vm.wait_for_open_port(9080)
    vm.wait_for_open_port(9092)

    vm.succeed("""
      jq '.extensionRequestStoreFile = "/tmp/mcp-extension-write-store/extension-requests.json"
      | .extensionRequestTargetHosts = ["deployd-vm"]
      | .approvedExtensionSources = {
          "music-playlists-pack": {
            "url": "https://example.invalid/should-not-leak.git",
            "metadataPath": "/should/not/leak/extensions/packs/music-playlists/metadata.json",
            "approvedRevisions": ["90163149478f58fe4c4e4b8a150d7330f752f188"]
          }
        }
      | .approvedExtensionPacks = {
          "music-playlists": {
            "packVersion": "0.1.0",
            "lane": "generic-app",
            "logicalSecrets": [
              {"name": "music-root", "required": false, "description": "optional media grant"}
            ],
            "publicationDefaults": {"suggestedAccess": "lan", "requiresExplicitPublicApproval": true},
            "approvedSourceIds": ["music-playlists-pack"],
            "rendererPath": "/should/not/leak/bin/render"
          }
        }' /etc/homelab-control-plane/config.json > /tmp/control-plane-config.json
      mv /tmp/control-plane-config.json /etc/homelab-control-plane/config.json
      rm -rf /tmp/mcp-extension-write-store /tmp/fake-extension-deployd-request.json
      systemctl restart homelab-control-plane.service
    """)
    vm.wait_for_unit("homelab-control-plane.service")
    vm.wait_for_open_port(9080)

    vm.succeed("""curl -sS http://127.0.0.1:9092/health | jq -e '.ok == true and .service == "homelab-mcp-extensions"'""")
    vm.succeed("ss -ltn '( sport = :9092 )' | grep -F '127.0.0.1:9092'")
    vm.fail("ss -ltn '( sport = :9092 )' | grep -F '0.0.0.0:9092'")

    vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}' http://127.0.0.1:9092/mcp | jq -e '.result.serverInfo.name == "homelab-mcp-extensions"'""")
    vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}' http://127.0.0.1:9092/mcp > /tmp/mcp-ext-tools.json""")
    vm.succeed("""jq -e '([.result.tools[].name] | sort) == ["get_extension_request","list_extension_packs","list_extension_requests","list_extension_sources","propose_extension_instance","validate_extension_instance"]' /tmp/mcp-ext-tools.json""")
    vm.succeed("""jq -e 'all(.result.tools[].name; (test("shell|ssh|file|restart|switch|deploy") | not))' /tmp/mcp-ext-tools.json""")

    vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"list_extension_sources","arguments":{}}}' http://127.0.0.1:9092/mcp > /tmp/mcp-ext-sources.json""")
    vm.succeed("""jq -e '.result.isError == false and .result.structuredContent.sources[0].sourceId == "music-playlists-pack" and .result.structuredContent.sources[0].approvedRevisions == ["90163149478f58fe4c4e4b8a150d7330f752f188"]' /tmp/mcp-ext-sources.json""")
    vm.fail("grep -F 'example.invalid' /tmp/mcp-ext-sources.json")
    vm.fail("grep -F '/should/not/leak' /tmp/mcp-ext-sources.json")

    vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"list_extension_packs","arguments":{}}}' http://127.0.0.1:9092/mcp > /tmp/mcp-ext-packs.json""")
    vm.succeed("""jq -e '.result.isError == false and .result.structuredContent.packs[0].packId == "music-playlists" and .result.structuredContent.packs[0].allowedAccess == ["lan","lan+vpn"] and .result.structuredContent.packs[0].logicalSecrets[0].name == "music-root"' /tmp/mcp-ext-packs.json""")
    vm.fail("grep -F 'rendererPath' /tmp/mcp-ext-packs.json")
    vm.fail("grep -F '/should/not/leak' /tmp/mcp-ext-packs.json")
    vm.fail("grep -F '/run/secrets' /tmp/mcp-ext-packs.json")
    vm.fail("grep -F 'Bearer' /tmp/mcp-ext-packs.json")

    vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"propose_extension_instance","arguments":{
      "apiVersion":"homelab.extensionRequest/v1alpha1",
      "kind":"ExtensionInstanceRequest",
      "requestId":"music-playlists-canary-request",
      "mode":"canary",
      "enabled":true,
      "targetHost":"deployd-vm",
      "sourceId":"music-playlists-pack",
      "revision":"90163149478f58fe4c4e4b8a150d7330f752f188",
      "packId":"music-playlists",
      "instanceId":"music-playlists-canary",
      "settings":{"port":18082,"title":"demo"},
      "publish":{"host":"music-playlists-canary.mundus.in","access":"lan"},
      "logicalSecrets":{"music-root":"music-playlists-root"}
    }}}' http://127.0.0.1:9092/mcp > /tmp/mcp-ext-propose.json""")
    vm.succeed("""jq -e '.result.isError == false and .result.structuredContent.ok == true and .result.structuredContent.request.requestId == "music-playlists-canary-request" and .result.structuredContent.validation.ok == true and .result.structuredContent.deployment == {}' /tmp/mcp-ext-propose.json""")
    vm.fail("test -e /tmp/fake-extension-deployd-request.json")

    vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"validate_extension_instance","arguments":{"requestId":"music-playlists-canary-request"}}}' http://127.0.0.1:9092/mcp > /tmp/mcp-ext-validate.json""")
    vm.succeed("""jq -e '.result.isError == false and .result.structuredContent.ok == true and .result.structuredContent.validation.ok == true and .result.structuredContent.deployment == {}' /tmp/mcp-ext-validate.json""")

    vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"list_extension_requests","arguments":{}}}' http://127.0.0.1:9092/mcp > /tmp/mcp-ext-requests.json""")
    vm.succeed("""jq -e '.result.isError == false and .result.structuredContent.summary.total == 1 and .result.structuredContent.items[0].requestId == "music-playlists-canary-request" and (.result.structuredContent.items[0] | has("request") | not)' /tmp/mcp-ext-requests.json""")

    vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":8,"method":"tools/call","params":{"name":"get_extension_request","arguments":{"requestId":"music-playlists-canary-request"}}}' http://127.0.0.1:9092/mcp > /tmp/mcp-ext-get.json""")
    vm.succeed("""jq -e '.result.isError == false and .result.structuredContent.request.logicalSecrets["music-root"] == "music-playlists-root" and .result.structuredContent.request.settings.port == 18082' /tmp/mcp-ext-get.json""")
    vm.fail("grep -F '/run/secrets' /tmp/mcp-ext-get.json")
    vm.fail("grep -F 'Bearer' /tmp/mcp-ext-get.json")
    vm.fail("grep -F 'raw' /tmp/mcp-ext-get.json")

    vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"propose_extension_instance","arguments":{"apiVersion":"homelab.extensionRequest/v1alpha1","kind":"ExtensionInstanceRequest","requestId":"bad-shell","mode":"canary","enabled":true,"targetHost":"deployd-vm","sourceId":"music-playlists-pack","revision":"90163149478f58fe4c4e4b8a150d7330f752f188","packId":"music-playlists","instanceId":"bad-shell","settings":{"port":18083},"command":"/bin/sh"}}}' http://127.0.0.1:9092/mcp > /tmp/mcp-ext-bad-command.json""")
    vm.succeed("""jq -e '.result.isError == true and .result.structuredContent.error == "unsupported field: command"' /tmp/mcp-ext-bad-command.json""")

    vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":10,"method":"tools/call","params":{"name":"propose_extension_instance","arguments":{"apiVersion":"homelab.extensionRequest/v1alpha1","kind":"ExtensionInstanceRequest","requestId":"bad-token","mode":"canary","enabled":true,"targetHost":"deployd-vm","sourceId":"music-playlists-pack","revision":"90163149478f58fe4c4e4b8a150d7330f752f188","packId":"music-playlists","instanceId":"bad-token","settings":{"apiToken":"plaintext"}}}}' http://127.0.0.1:9092/mcp > /tmp/mcp-ext-bad-token.json""")
    vm.succeed("""jq -e '.result.isError == true and (.result.structuredContent.error | contains("secret-like field is not allowed in settings"))' /tmp/mcp-ext-bad-token.json""")

    vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":11,"method":"tools/call","params":{"name":"propose_extension_instance","arguments":{"apiVersion":"homelab.extensionRequest/v1alpha1","kind":"ExtensionInstanceRequest","requestId":"bad-path","mode":"canary","enabled":true,"targetHost":"deployd-vm","sourceId":"music-playlists-pack","revision":"90163149478f58fe4c4e4b8a150d7330f752f188","packId":"music-playlists","instanceId":"bad-path","settings":{"port":18084},"secretPath":"/run/secrets/nope"}}}' http://127.0.0.1:9092/mcp > /tmp/mcp-ext-bad-path.json""")
    vm.succeed("""jq -e '.result.isError == true and .result.structuredContent.error == "unsupported field: secretPath"' /tmp/mcp-ext-bad-path.json""")
    vm.fail("grep -F '/run/secrets/nope' /tmp/mcp-ext-bad-path.json")

    vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":111,"method":"tools/call","params":{"name":"propose_extension_instance","arguments":{"apiVersion":"homelab.extensionRequest/v1alpha1","kind":"ExtensionInstanceRequest","requestId":"bad-value-secret-path","mode":"canary","enabled":true,"targetHost":"deployd-vm","sourceId":"music-playlists-pack","revision":"90163149478f58fe4c4e4b8a150d7330f752f188","packId":"music-playlists","instanceId":"bad-value-secret-path","settings":{"env":{"FOO":"/run/secrets/nope"}}}}}' http://127.0.0.1:9092/mcp > /tmp/mcp-ext-bad-value-secret-path.json""")
    vm.succeed("""jq -e '.result.isError == true and (.result.structuredContent.error | contains("secret-like value is not allowed in settings: settings.env.FOO"))' /tmp/mcp-ext-bad-value-secret-path.json""")
    vm.fail("grep -F '/run/secrets/nope' /tmp/mcp-ext-bad-value-secret-path.json")

    vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":112,"method":"tools/call","params":{"name":"propose_extension_instance","arguments":{"apiVersion":"homelab.extensionRequest/v1alpha1","kind":"ExtensionInstanceRequest","requestId":"bad-value-bearer","mode":"canary","enabled":true,"targetHost":"deployd-vm","sourceId":"music-playlists-pack","revision":"90163149478f58fe4c4e4b8a150d7330f752f188","packId":"music-playlists","instanceId":"bad-value-bearer","settings":{"env":{"FOO":"Bearer super-secret-token"}}}}}' http://127.0.0.1:9092/mcp > /tmp/mcp-ext-bad-value-bearer.json""")
    vm.succeed("""jq -e '.result.isError == true and (.result.structuredContent.error | contains("secret-like value is not allowed in settings: settings.env.FOO"))' /tmp/mcp-ext-bad-value-bearer.json""")
    vm.fail("grep -F 'super-secret-token' /tmp/mcp-ext-bad-value-bearer.json")

    vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":113,"method":"tools/call","params":{"name":"propose_extension_instance","arguments":{"apiVersion":"homelab.extensionRequest/v1alpha1","kind":"ExtensionInstanceRequest","requestId":"bad-policy-value","mode":"canary","enabled":true,"targetHost":"deployd-vm","sourceId":"music-playlists-pack","revision":"90163149478f58fe4c4e4b8a150d7330f752f188","packId":"music-playlists","instanceId":"bad-policy-value","settings":{"port":18086},"operatorPolicy":{"backupProfile":"token=super-secret"}}}}' http://127.0.0.1:9092/mcp > /tmp/mcp-ext-bad-policy-value.json""")
    vm.succeed("""jq -e '.result.isError == true and (.result.structuredContent.error | contains("secret-like value is not allowed in operatorPolicy: operatorPolicy.backupProfile"))' /tmp/mcp-ext-bad-policy-value.json""")
    vm.fail("grep -F 'super-secret' /tmp/mcp-ext-bad-policy-value.json")

    vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":114,"method":"tools/call","params":{"name":"propose_extension_instance","arguments":{"apiVersion":"homelab.extensionRequest/v1alpha1","kind":"ExtensionInstanceRequest","requestId":"bad-logical-secret-value","mode":"canary","enabled":true,"targetHost":"deployd-vm","sourceId":"music-playlists-pack","revision":"90163149478f58fe4c4e4b8a150d7330f752f188","packId":"music-playlists","instanceId":"bad-logical-secret-value","settings":{"port":18087},"logicalSecrets":{"music-root":"/run/secrets/nope"}}}}' http://127.0.0.1:9092/mcp > /tmp/mcp-ext-bad-logical-secret-value.json""")
    vm.succeed("""jq -e '.result.isError == true and .result.structuredContent.error == "invalid logical secret binding: music-root"' /tmp/mcp-ext-bad-logical-secret-value.json""")
    vm.fail("grep -F '/run/secrets/nope' /tmp/mcp-ext-bad-logical-secret-value.json")

    vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":12,"method":"tools/call","params":{"name":"propose_extension_instance","arguments":{"apiVersion":"homelab.extensionRequest/v1alpha1","kind":"ExtensionInstanceRequest","requestId":"bad-public","mode":"canary","enabled":true,"targetHost":"deployd-vm","sourceId":"music-playlists-pack","revision":"90163149478f58fe4c4e4b8a150d7330f752f188","packId":"music-playlists","instanceId":"bad-public","settings":{"port":18085},"publish":{"host":"bad-public.mundus.in","access":"public"}}}}' http://127.0.0.1:9092/mcp > /tmp/mcp-ext-bad-public.json""")
    vm.succeed("""jq -e '.result.isError == true and .result.structuredContent.error == "public access is not allowed in phase1"' /tmp/mcp-ext-bad-public.json""")

    vm.succeed("""curl -sS -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":13,"method":"tools/call","params":{"name":"request_extension_deploy","arguments":{"requestId":"music-playlists-canary-request"}}}' http://127.0.0.1:9092/mcp > /tmp/mcp-ext-no-deploy.json""")
    vm.succeed("""jq -e '.result.isError == true and .result.structuredContent.error == "unsupported tool"' /tmp/mcp-ext-no-deploy.json""")
  '';
}
