{pkgs}: let
  python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
  resolver = ../scripts/resolve-generic-web-flake-command.py;
  renderer = ../scripts/render-generic-web-flake-app.py;
  schemaSettings = ../schemas/extensions/generic-web-flake-app-settings-v1alpha1.schema.json;
  schemaSource = ../schemas/extensions/source-registry-v1alpha1.schema.json;
  schemaInstance = ../schemas/extensions/instance-v1alpha1.schema.json;
  schemaIr = ../schemas/extensions/extension-ir-v1alpha1.schema.json;

  tinyFlake = pkgs.runCommand "generic-web-resolver-tiny-flake" {} ''
    mkdir -p $out
    cat > $out/flake.lock <<'EOF'
    {"nodes":{"root":{}},"root":"root","version":7}
    EOF
    cat > $out/flake.nix <<'EOF'
    {
      outputs = { self }:
        let
          system = "x86_64-linux";
          server = derivation {
            name = "server";
            inherit system;
            builder = "/run/current-system/sw/bin/bash";
            args = ["-c" "mkdir -p $out/bin; cat > $out/bin/server <<'SCRIPT'\n#!/run/current-system/sw/bin/bash\nexec /run/current-system/sw/bin/python3 \"$@\"\nSCRIPT\nchmod +x $out/bin/server\n"];
          };
        in {
          packages.x86_64-linux.server = server;
          apps.x86_64-linux.server = { type = "app"; program = "${pkgs.python3}/bin/python3"; };
        };
    }
    EOF
  '';

  badProgramFlake = pkgs.runCommand "generic-web-resolver-bad-program-flake" {} ''
    mkdir -p $out
    cat > $out/flake.lock <<'EOF'
    {"nodes":{"root":{}},"root":"root","version":7}
    EOF
    cat > $out/flake.nix <<'EOF'
    { outputs = { self }: { apps.x86_64-linux.server = { type = "app"; program = "python3"; }; }; }
    EOF
  '';

  shellishProgramFlake = pkgs.runCommand "generic-web-resolver-shellish-program-flake" {} ''
    mkdir -p $out
    cat > $out/flake.lock <<'EOF'
    {"nodes":{"root":{}},"root":"root","version":7}
    EOF
    cat > $out/flake.nix <<'EOF'
    { outputs = { self }: { apps.x86_64-linux.server = { type = "app"; program = "/nix/store/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-shellish/bin/server;touch-bad"; }; }; }
    EOF
  '';

  registryFor = url: fixtureOnly: pkgs.writeText "resolver-sources.json" (builtins.toJSON {
    apiVersion = "homelab.extensions.sources/v1alpha1";
    kind = "SourceRegistry";
    sources = [{
      id = "wellness-web-app";
      type = "git";
      inherit url fixtureOnly;
      metadataPath = "flake.nix";
      approvedRevisions = [{
        rev = "0123456789abcdef0123456789abcdef01234567";
        approvedAt = "2026-05-22T00:00:00Z";
        approvedBy = "tester";
        narHash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
        lockDigest = "lock-v1";
      }];
    }];
  });

  registry = registryFor "${tinyFlake}" true;
  rendererRegistry = registryFor "https://example.invalid/wellness.git" false;
  badProgramRegistry = registryFor "${badProgramFlake}" true;
  shellishProgramRegistry = registryFor "${shellishProgramFlake}" true;
  wrappedLocalRegistry = registryFor "git+file:///tmp/nope" true;

  instance = pkgs.writeText "resolver-instance.json" ''
    {
      "apiVersion": "homelab.instance/v1alpha1",
      "kind": "ExtensionInstance",
      "instanceId": "wellness-web-canary",
      "enabled": true,
      "targetHost": "dawnstar",
      "sourceId": "wellness-web-app",
      "revision": "0123456789abcdef0123456789abcdef01234567",
      "packId": "generic-web-flake-app",
      "settings": {},
      "logicalSecrets": {"session-secret": "wellness-session-secret"},
      "operatorPolicy": {"allowPublicExposure": false}
    }
  '';

  baseSettings = ../tests/fixtures/extensions/generic-web-flake-app-settings.valid.json;
  packageSettings = pkgs.runCommand "resolver-package-settings.json" {} ''
    ${pkgs.jq}/bin/jq '.server.attrPath = "packages.x86_64-linux.server" | .server.outputKind = "package" | .server.binName = "hello"' ${baseSettings} > $out
  '';
  missingBinSettings = pkgs.runCommand "resolver-missing-bin-settings.json" {} ''
    ${pkgs.jq}/bin/jq '.server.attrPath = "packages.x86_64-linux.server" | .server.outputKind = "package" | del(.server.binName)' ${baseSettings} > $out
  '';
  badSourceSettings = pkgs.runCommand "resolver-bad-source-settings.json" {} ''
    ${pkgs.jq}/bin/jq '.flake.sourceId = "unknown-source"' ${baseSettings} > $out
  '';
  badRevisionSettings = pkgs.runCommand "resolver-bad-revision-settings.json" {} ''
    ${pkgs.jq}/bin/jq '.flake.revision = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"' ${baseSettings} > $out
  '';
  badHashSettings = pkgs.runCommand "resolver-bad-hash-settings.json" {} ''
    ${pkgs.jq}/bin/jq '.flake.narHash = "sha256-BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB="' ${baseSettings} > $out
  '';
  badSystemSettings = pkgs.runCommand "resolver-bad-system-settings.json" {} ''
    ${pkgs.jq}/bin/jq '.server.attrPath = "apps.aarch64-linux.server"' ${baseSettings} > $out
  '';
  missingExecutableSettings = pkgs.runCommand "resolver-missing-executable-settings.json" {} ''
    ${pkgs.jq}/bin/jq '.server.attrPath = "packages.x86_64-linux.server" | .server.outputKind = "package" | .server.binName = "missing-server"' ${baseSettings} > $out
  '';
  fakeNix = pkgs.writeShellScript "generic-web-resolver-fake-nix" ''
    echo "$@" >> /tmp/fake-nix.log
    case "$*" in
      *" hash path "*) echo "sha256-fixtureHash=" ;;
      *" build "*) echo "${pkgs.hello}" ;;
      *" eval "*) echo "${pkgs.hello}/bin/hello" ;;
      *) echo "unexpected fake nix args" >&2; exit 1 ;;
    esac
  '';

  commonArgs = "--settings-schema ${schemaSettings} --registry-schema ${schemaSource} --instance ${instance} --instance-schema ${schemaInstance} --nix-bin ${pkgs.nix}/bin/nix --realizer-shell ${pkgs.runtimeShell}";
  fakeCommonArgs = "--settings-schema ${schemaSettings} --registry-schema ${schemaSource} --instance ${instance} --instance-schema ${schemaInstance} --nix-bin ${fakeNix} --realizer-shell ${pkgs.runtimeShell}";
  checkScript = pkgs.writeShellScript "generic-web-flake-app-resolver-check" ''
    set -euo pipefail

    rm -f /tmp/fake-nix.log
    ${python}/bin/python ${resolver} --settings ${baseSettings} --registry ${rendererRegistry} ${fakeCommonArgs} --out /tmp/app-argv.json
    ${python}/bin/python - <<'PY'
import json
from pathlib import Path
argv = json.loads(Path('/tmp/app-argv.json').read_text())
assert argv[0].startswith('/nix/store/') and argv[0].endswith('/bin/hello'), argv
assert argv[1:] == ['--port', '18088'], argv
assert all('sh -c' not in item for item in argv), argv
assert all(not any(ch in item for ch in ';&|`$<>') for item in argv), argv
PY
    grep -F 'git+https://example.invalid/wellness.git?rev=0123456789abcdef0123456789abcdef01234567&narHash=sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA%3D#apps.x86_64-linux.server.program' /tmp/fake-nix.log

    ${python}/bin/python ${renderer} --settings ${baseSettings} --settings-schema ${schemaSettings} --registry ${rendererRegistry} --registry-schema ${schemaSource} --instance ${instance} --instance-schema ${schemaInstance} --resolved-command /tmp/app-argv.json --out /tmp/app-ir.json
    ${python}/bin/python ${../scripts/validate-extension-schemas.py} ${schemaIr} /tmp/app-ir.json

    rm -f /tmp/fake-nix.log
    ${python}/bin/python ${resolver} --settings ${packageSettings} --registry ${rendererRegistry} ${fakeCommonArgs} --out /tmp/package-argv.json
    ${python}/bin/python - <<'PY'
import json
from pathlib import Path
argv = json.loads(Path('/tmp/package-argv.json').read_text())
assert argv[0].startswith('/nix/store/') and argv[0].endswith('/bin/hello'), argv
PY
    grep -F 'git+https://example.invalid/wellness.git?rev=0123456789abcdef0123456789abcdef01234567&narHash=sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA%3D#packages.x86_64-linux.server' /tmp/fake-nix.log

    if ${python}/bin/python ${resolver} --settings ${missingExecutableSettings} --registry ${rendererRegistry} ${fakeCommonArgs} --out /tmp/bad-argv.json 2>/tmp/missing-executable.err; then
      echo "unexpected missing executable success" >&2
      exit 1
    fi
    grep -F 'resolved package command must exist and be executable' /tmp/missing-executable.err

    for bad in ${badSourceSettings} ${badRevisionSettings} ${badHashSettings} ${badSystemSettings} ${missingBinSettings}; do
      if ${python}/bin/python ${resolver} --settings "$bad" --registry ${registry} ${commonArgs} --allow-fixture-local-source --out /tmp/bad-argv.json 2>/tmp/bad.err; then
        echo "unexpected resolver success for $bad" >&2
        exit 1
      fi
      if grep -E '/tmp/nope|Bearer|token=' /tmp/bad.err; then
        echo "unsafe resolver error output" >&2
        exit 1
      fi
    done

    if ${python}/bin/python ${resolver} --settings ${baseSettings} --registry ${registry} ${commonArgs} --out /tmp/bad-argv.json 2>/tmp/no-fixture.err; then
      echo "unexpected local fixture source success without flag" >&2
      exit 1
    fi
    if grep -F '${tinyFlake}' /tmp/no-fixture.err; then
      echo "local fixture path leaked" >&2
      exit 1
    fi

    if ${python}/bin/python ${resolver} --settings ${baseSettings} --registry ${wrappedLocalRegistry} ${commonArgs} --allow-fixture-local-source --out /tmp/bad-argv.json 2>/tmp/wrapped.err; then
      echo "unexpected wrapped local source success" >&2
      exit 1
    fi
    if grep -F 'git+file:///tmp/nope' /tmp/wrapped.err; then
      echo "wrapped local source leaked" >&2
      exit 1
    fi

    if ${python}/bin/python ${resolver} --settings ${baseSettings} --registry ${badProgramRegistry} ${commonArgs} --allow-fixture-local-source --out /tmp/bad-argv.json 2>/tmp/bad-program.err; then
      echo "unexpected non-store app program success" >&2
      exit 1
    fi
    grep -F 'resolved app program must reference a built /nix/store closure' /tmp/bad-program.err

    if ${python}/bin/python ${resolver} --settings ${baseSettings} --registry ${shellishProgramRegistry} ${commonArgs} --allow-fixture-local-source --out /tmp/bad-argv.json 2>/tmp/shellish-program.err; then
      echo "unexpected shellish app program success" >&2
      exit 1
    fi
    grep -F 'resolved app program contains unsafe path characters' /tmp/shellish-program.err
  '';
in
pkgs.testers.runNixOSTest {
  name = "generic-web-flake-app-resolver";
  nodes.vm = {...}: {
    system.stateVersion = "25.05";
    nix.settings.experimental-features = ["nix-command" "flakes"];
    nix.settings.sandbox = false;
    environment.systemPackages = [pkgs.nix python pkgs.jq pkgs.runtimeShellPackage pkgs.python3];
    system.extraDependencies = [tinyFlake badProgramFlake shellishProgramFlake pkgs.runtimeShellPackage pkgs.python3];
  };
  testScript = ''
    start_all()
    vm.wait_for_unit("multi-user.target")
    vm.succeed("${checkScript}")
  '';
}
