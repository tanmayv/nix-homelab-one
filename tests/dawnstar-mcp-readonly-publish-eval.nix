{
  pkgs,
  lib,
  dawnstarConfig,
}: let
  assertEq = name: expected: actual:
    lib.asserts.assertMsg (expected == actual) "${name} mismatch";

  assertions = [
    (assertEq "mcp enabled" true dawnstarConfig.homelab.core.mcp.readOnly.enable)
    (assertEq "mcp redactUpstreams" true dawnstarConfig.homelab.core.mcp.readOnly.redactUpstreams)
    (assertEq "mcp unit exists" true (dawnstarConfig.systemd.services ? homelab-mcp-readonly))
    (assertEq "mcp app access" "lan+vpn" dawnstarConfig.homelab.services.apps."homelab-mcp.mundus.in".access)
    (assertEq "mcp app upstream" "http://127.0.0.1:9091" dawnstarConfig.homelab.services.apps."homelab-mcp.mundus.in".upstream)
    (assertEq "mcp app websockets" false dawnstarConfig.homelab.services.apps."homelab-mcp.mundus.in".websockets)
  ];

  proof = builtins.deepSeq assertions {
    enabled = dawnstarConfig.homelab.core.mcp.readOnly.enable;
    redactUpstreams = dawnstarConfig.homelab.core.mcp.readOnly.redactUpstreams;
    publishedHost = dawnstarConfig.homelab.services.apps."homelab-mcp.mundus.in".host;
    publishedAccess = dawnstarConfig.homelab.services.apps."homelab-mcp.mundus.in".access;
    publishedUpstream = dawnstarConfig.homelab.services.apps."homelab-mcp.mundus.in".upstream;
  };
in
  pkgs.writeText "dawnstar-mcp-readonly-publish-eval.json" (builtins.toJSON proof)
