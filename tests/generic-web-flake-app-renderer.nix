{pkgs}: let
  python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
  renderer = ../scripts/render-generic-web-flake-app.py;
  schemaSettings = ../schemas/extensions/generic-web-flake-app-settings-v1alpha1.schema.json;
  schemaSource = ../schemas/extensions/source-registry-v1alpha1.schema.json;
  schemaInstance = ../schemas/extensions/instance-v1alpha1.schema.json;
  schemaIr = ../schemas/extensions/extension-ir-v1alpha1.schema.json;
  fixtures = ../tests/fixtures/extensions/generic-web-flake-app-renderer;

  server = pkgs.runCommand "generic-web-renderer-server" {} ''
    mkdir -p $out/bin
    cp ${pkgs.python3}/bin/python3 $out/bin/server
  '';
  resolvedCommand = pkgs.writeText "resolved-command.json" (builtins.toJSON ["${server}/bin/server" "-m" "http.server" "18088"]);
  badResolvedCommand = pkgs.writeText "bad-resolved-command.json" (builtins.toJSON ["python3" "-m" "http.server" "18088"]);

  badSourceSettings = pkgs.runCommand "bad-source-settings.json" {} ''
    ${pkgs.jq}/bin/jq '.flake.sourceId = "unknown-source"' ${fixtures}/settings.valid.json > $out
  '';
  badRevisionSettings = pkgs.runCommand "bad-revision-settings.json" {} ''
    ${pkgs.jq}/bin/jq '.flake.revision = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"' ${fixtures}/settings.valid.json > $out
  '';
  badNarHashSettings = pkgs.runCommand "bad-narhash-settings.json" {} ''
    ${pkgs.jq}/bin/jq '.flake.narHash = "sha256-BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB="' ${fixtures}/settings.valid.json > $out
  '';
  badAttrSystemSettings = pkgs.runCommand "bad-attr-system-settings.json" {} ''
    ${pkgs.jq}/bin/jq '.server.attrPath = "apps.aarch64-linux.server"' ${fixtures}/settings.valid.json > $out
  '';
  badLocalSourceRegistry = pkgs.runCommand "bad-local-source-registry.json" {} ''
    ${pkgs.jq}/bin/jq '.sources[0].url = "file:///tmp/nope"' ${fixtures}/sources.json > $out
  '';
  badWrappedLocalSourceRegistry = pkgs.runCommand "bad-wrapped-local-source-registry.json" {} ''
    ${pkgs.jq}/bin/jq '.sources[0].url = "git+file:///tmp/nope"' ${fixtures}/sources.json > $out
  '';
  badIrPath = pkgs.writeText "bad-ir-path.json" ''
    {
      "apiVersion": "extension-ir/v1alpha1",
      "kind": "ExtensionIR",
      "instanceId": "bad-ir-path",
      "services": [{"name":"server","runtime":{"type":"package-command","command":["/nix/store/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-demo/bin/server"]}}],
      "publishRequests": [{"host":"bad.mundus.in","service":"server","portName":"http","access":"lan","path":"../bad"}]
    }
  '';
in
pkgs.runCommand "generic-web-flake-app-renderer" {} ''
  ${python}/bin/python ${../scripts/validate-extension-schemas.py} \
    ${schemaSource} ${fixtures}/sources.json \
    ${schemaInstance} ${fixtures}/instance.json \
    ${schemaSettings} ${fixtures}/settings.valid.json

  ${python}/bin/python ${renderer} \
    --settings ${fixtures}/settings.valid.json \
    --settings-schema ${schemaSettings} \
    --registry ${fixtures}/sources.json \
    --registry-schema ${schemaSource} \
    --instance ${fixtures}/instance.json \
    --instance-schema ${schemaInstance} \
    --resolved-command ${resolvedCommand} \
    --out /tmp/generic-web-ir.json

  ${python}/bin/python ${../scripts/validate-extension-schemas.py} ${schemaIr} /tmp/generic-web-ir.json

  ${python}/bin/python - <<'PY'
import json
from pathlib import Path
ir = json.loads(Path('/tmp/generic-web-ir.json').read_text())
service = ir['services'][0]
runtime = service['runtime']
cmd = runtime['command']
source = runtime['source']
assert cmd[0].startswith('/nix/store/') and cmd[0].endswith('/bin/server'), cmd
assert all('sh -c' not in item for item in cmd), cmd
assert all(not any(ch in item for ch in ';&|`$<>') for item in cmd), cmd
assert source == {
  'type': 'nix-flake',
  'sourceId': 'wellness-web-app',
  'revision': '0123456789abcdef0123456789abcdef01234567',
  'narHash': 'sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=',
  'lockDigest': 'lock-v1',
  'attrPath': 'apps.x86_64-linux.server',
  'outputKind': 'app',
}, source
assert service['secretRefs'] == [{'logicalName': 'session-secret', 'secretId': 'wellness-session-secret'}], service
assert service['stateDirs'][0]['logicalName'] == 'data', service
assert ir['healthChecks'][0]['path'] == '/health', ir
assert ir['publishRequests'][0] == {
  'host': 'wellness-canary.mundus.in',
  'service': 'server',
  'portName': 'http',
  'access': 'lan',
  'path': '/',
  'websockets': False,
}, ir['publishRequests'][0]
assert ir['backupItems'][0]['stateDir'] == 'data', ir
PY

  for bad in ${badSourceSettings} ${badRevisionSettings} ${badNarHashSettings} ${badAttrSystemSettings}; do
    if ${python}/bin/python ${renderer} --settings "$bad" --settings-schema ${schemaSettings} --registry ${fixtures}/sources.json --registry-schema ${schemaSource} --instance ${fixtures}/instance.json --instance-schema ${schemaInstance} --resolved-command ${resolvedCommand} --out /tmp/bad-ir.json 2>/tmp/bad.err; then
      echo "unexpected renderer success for $bad" >&2
      exit 1
    fi
    if grep -E '/tmp/nope|Bearer|token=' /tmp/bad.err; then
      echo "unsafe error output" >&2
      exit 1
    fi
  done

  if ${python}/bin/python ${renderer} --settings ${fixtures}/settings.valid.json --settings-schema ${schemaSettings} --registry ${badLocalSourceRegistry} --registry-schema ${schemaSource} --instance ${fixtures}/instance.json --instance-schema ${schemaInstance} --resolved-command ${resolvedCommand} --out /tmp/bad-ir.json 2>/tmp/bad-local.err; then
    echo "unexpected renderer success for local source registry" >&2
    exit 1
  fi
  if grep -F 'file:///tmp/nope' /tmp/bad-local.err; then
    echo "local path/source URL leaked in error" >&2
    exit 1
  fi

  if ${python}/bin/python ${renderer} --settings ${fixtures}/settings.valid.json --settings-schema ${schemaSettings} --registry ${badWrappedLocalSourceRegistry} --registry-schema ${schemaSource} --instance ${fixtures}/instance.json --instance-schema ${schemaInstance} --resolved-command ${resolvedCommand} --out /tmp/bad-ir.json 2>/tmp/bad-wrapped-local.err; then
    echo "unexpected renderer success for wrapped local source registry" >&2
    exit 1
  fi
  if grep -F 'git+file:///tmp/nope' /tmp/bad-wrapped-local.err; then
    echo "wrapped local path/source URL leaked in error" >&2
    exit 1
  fi

  if ${python}/bin/python ${renderer} --settings ${fixtures}/settings.valid.json --settings-schema ${schemaSettings} --registry ${fixtures}/sources.json --registry-schema ${schemaSource} --instance ${fixtures}/instance.json --instance-schema ${schemaInstance} --resolved-command ${badResolvedCommand} --out /tmp/bad-ir.json 2>/tmp/bad-command.err; then
    echo "unexpected renderer success for non-store command" >&2
    exit 1
  fi
  grep -F 'resolvedCommand[0] must reference a built /nix/store closure' /tmp/bad-command.err

  if ${python}/bin/python ${../scripts/validate-extension-schemas.py} ${schemaIr} ${badIrPath}; then
    echo "unexpected valid IR path fixture" >&2
    exit 1
  fi

  touch $out
''
