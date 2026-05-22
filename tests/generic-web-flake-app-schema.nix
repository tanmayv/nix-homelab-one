{pkgs}: let
  python = pkgs.python3.withPackages (ps: [ps.jsonschema]);
  schema = ../schemas/extensions/generic-web-flake-app-settings-v1alpha1.schema.json;
  valid = ../tests/fixtures/extensions/generic-web-flake-app-settings.valid.json;

  invalidShell = pkgs.writeText "generic-web-flake-invalid-shell.json" ''
    {
      "apiVersion": "homelab.genericWebFlakeApp/v1alpha1",
      "kind": "GenericWebFlakeAppSettings",
      "flake": {"sourceId":"demo-app","revision":"0123456789abcdef0123456789abcdef01234567","narHash":"sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=","system":"x86_64-linux"},
      "server": {"attrPath":"packages.x86_64-linux.server","args":["--ok", "$(rm -rf /)"],"port":18088},
      "publish": {"host":"demo.mundus.in","access":"lan"},
      "health": {"path":"/health","expect":200}
    }
  '';

  invalidPublic = pkgs.writeText "generic-web-flake-invalid-public.json" ''
    {
      "apiVersion": "homelab.genericWebFlakeApp/v1alpha1",
      "kind": "GenericWebFlakeAppSettings",
      "flake": {"sourceId":"demo-app","revision":"0123456789abcdef0123456789abcdef01234567","narHash":"sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=","system":"x86_64-linux"},
      "server": {"attrPath":"packages.x86_64-linux.server","port":18088},
      "publish": {"host":"demo.mundus.in","access":"public"},
      "health": {"path":"/health","expect":200}
    }
  '';

  invalidSecretPath = pkgs.writeText "generic-web-flake-invalid-secret-path.json" ''
    {
      "apiVersion": "homelab.genericWebFlakeApp/v1alpha1",
      "kind": "GenericWebFlakeAppSettings",
      "flake": {"sourceId":"demo-app","revision":"0123456789abcdef0123456789abcdef01234567","narHash":"sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=","system":"x86_64-linux"},
      "server": {"attrPath":"packages.x86_64-linux.server","port":18088},
      "publish": {"host":"demo.mundus.in","access":"lan"},
      "health": {"path":"/health","expect":200},
      "env": {"APP_HINT":"/run/secrets/nope"}
    }
  '';

  invalidSecretEnvName = pkgs.writeText "generic-web-flake-invalid-secret-env-name.json" ''
    {
      "apiVersion": "homelab.genericWebFlakeApp/v1alpha1",
      "kind": "GenericWebFlakeAppSettings",
      "flake": {"sourceId":"demo-app","revision":"0123456789abcdef0123456789abcdef01234567","narHash":"sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=","system":"x86_64-linux"},
      "server": {"attrPath":"packages.x86_64-linux.server","port":18088},
      "publish": {"host":"demo.mundus.in","access":"lan"},
      "health": {"path":"/health","expect":200},
      "env": {"SESSION_SECRET":"plaintext"}
    }
  '';

  invalidDsnEnvValue = pkgs.writeText "generic-web-flake-invalid-dsn-env-value.json" ''
    {
      "apiVersion": "homelab.genericWebFlakeApp/v1alpha1",
      "kind": "GenericWebFlakeAppSettings",
      "flake": {"sourceId":"demo-app","revision":"0123456789abcdef0123456789abcdef01234567","narHash":"sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=","system":"x86_64-linux"},
      "server": {"attrPath":"packages.x86_64-linux.server","port":18088},
      "publish": {"host":"demo.mundus.in","access":"lan"},
      "health": {"path":"/health","expect":200},
      "env": {"APP_DATABASE":"postgres://user:pass@db/app"}
    }
  '';

  invalidSqlitePath = pkgs.writeText "generic-web-flake-invalid-sqlite-path.json" ''
    {
      "apiVersion": "homelab.genericWebFlakeApp/v1alpha1",
      "kind": "GenericWebFlakeAppSettings",
      "flake": {"sourceId":"demo-app","revision":"0123456789abcdef0123456789abcdef01234567","narHash":"sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=","system":"x86_64-linux"},
      "server": {"attrPath":"packages.x86_64-linux.server","port":18088},
      "publish": {"host":"demo.mundus.in","access":"lan"},
      "health": {"path":"/health","expect":200},
      "db": {"type":"sqlite","stateDir":"data","relativePath":"/var/lib/app.db"}
    }
  '';

  invalidSqliteUndeclaredState = pkgs.writeText "generic-web-flake-invalid-sqlite-undeclared-state.json" ''
    {
      "apiVersion": "homelab.genericWebFlakeApp/v1alpha1",
      "kind": "GenericWebFlakeAppSettings",
      "flake": {"sourceId":"demo-app","revision":"0123456789abcdef0123456789abcdef01234567","narHash":"sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=","system":"x86_64-linux"},
      "server": {"attrPath":"packages.x86_64-linux.server","port":18088},
      "publish": {"host":"demo.mundus.in","access":"lan"},
      "health": {"path":"/health","expect":200},
      "stateDirs": [{"logicalName":"data","purpose":"app data"}],
      "db": {"type":"sqlite","stateDir":"missing","relativePath":"app.db"}
    }
  '';
in
pkgs.runCommand "generic-web-flake-app-schema" {} ''
  ${python}/bin/python ${../scripts/validate-extension-schemas.py} ${schema} ${valid}

  ${python}/bin/python - <<'PY' ${valid}
import json, sys
from pathlib import Path
payload = json.loads(Path(sys.argv[1]).read_text())
state_dirs = {item["logicalName"] for item in payload.get("stateDirs", [])}
db = payload.get("db") or {}
if db.get("type") == "sqlite" and db.get("stateDir") not in state_dirs:
    raise SystemExit("sqlite db.stateDir must reference declared stateDirs[].logicalName")
PY

  for fixture in ${invalidShell} ${invalidPublic} ${invalidSecretPath} ${invalidSecretEnvName} ${invalidDsnEnvValue} ${invalidSqlitePath}; do
    if ${python}/bin/python ${../scripts/validate-extension-schemas.py} ${schema} "$fixture"; then
      echo "unexpected valid fixture: $fixture" >&2
      exit 1
    fi
  done

  ${python}/bin/python ${../scripts/validate-extension-schemas.py} ${schema} ${invalidSqliteUndeclaredState}
  if ${python}/bin/python - <<'PY' ${invalidSqliteUndeclaredState}
import json, sys
from pathlib import Path
payload = json.loads(Path(sys.argv[1]).read_text())
state_dirs = {item["logicalName"] for item in payload.get("stateDirs", [])}
db = payload.get("db") or {}
if db.get("type") == "sqlite" and db.get("stateDir") not in state_dirs:
    raise SystemExit(1)
PY
  then
    echo "unexpected valid sqlite stateDir semantic fixture" >&2
    exit 1
  fi

  touch $out
''
