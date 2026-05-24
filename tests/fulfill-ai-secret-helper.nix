{ pkgs }:

pkgs.runCommand "fulfill-ai-secret-helper" {} ''
  set -euo pipefail

  repo="$TMPDIR/repo"
  mkdir -p "$repo/scripts" "$repo/homelab"
  cp ${../scripts/fulfill-ai-secret.sh} "$repo/scripts/fulfill-ai-secret.sh"
  chmod +x "$repo/scripts/fulfill-ai-secret.sh"

  first_line="$(head -n1 "$repo/scripts/fulfill-ai-secret.sh")"
  test "$first_line" = '#!/run/current-system/sw/bin/bash'

  cat > "$repo/.sops.yaml" <<'EOF'
keys:
  - &master_key age1master
  - &trusted_host_key age1trusted
  - &dawnstar_host_ssh_key age1dawnstar
  - &vps_host_ssh_key age1vps
EOF
  cat > "$repo/homelab/ai-secrets.nix" <<'EOF'
{ requests = {}; }
EOF

  fake_bin="$TMPDIR/fake-bin"
  mkdir -p "$fake_bin"

  cat > "$fake_bin/nix" <<'EOF'
#!${pkgs.bash}/bin/bash
set -euo pipefail
if [ "$1" = "eval" ]; then
  printf '{"app":"new-app","key":"api_key"}'
  exit 0
fi
if [ "$1" = "shell" ]; then
  shift
  while [ "$#" -gt 0 ] && [ "$1" != "-c" ]; do shift; done
  shift
  echo "fake nix exec: $*" >&2
  exec "$@"
fi
echo "unexpected fake nix invocation: $*" >&2
exit 1
EOF
  chmod +x "$fake_bin/nix"

  cat > "$fake_bin/sops" <<'EOF'
#!${pkgs.bash}/bin/bash
set -euo pipefail
echo "fake sops: $*" >&2
case "$1" in
  encrypt)
    file="''${@: -1}"
    printf '\nsops:\n  fake: true\n' >> "$file"
    ;;
  set)
    file="$2"
    key_path="$3"
    value_json="$4"
    python3 - "$file" "$key_path" "$value_json" <<'PY'
import json
import sys
file_name, key_path, value_json = sys.argv[1:]
key = key_path.strip('[]').strip('"')
value = json.loads(value_json)
with open(file_name, 'w') as f:
    f.write(f"{key}: {value}\n")
    f.write("sops:\n  fake: true\n")
PY
    ;;
  *)
    echo "unexpected fake sops invocation: $*" >&2
    exit 1
    ;;
esac
EOF
  chmod +x "$fake_bin/sops"

  env -i \
    PATH="$fake_bin":${pkgs.coreutils}/bin:${pkgs.gawk}/bin:${pkgs.gnused}/bin:${pkgs.python3}/bin \
    NIX_BIN="$fake_bin/nix" \
    PYTHON_BIN=${pkgs.python3}/bin/python3 \
    AWK_BIN=${pkgs.gawk}/bin/awk \
    SUDO_BIN=${pkgs.coreutils}/bin/env \
    ${pkgs.bash}/bin/bash "$repo/scripts/fulfill-ai-secret.sh" new-secret --stdin <<'EOF'
secret value with spaces
EOF

  grep -F 'api_key: secret value with spaces' "$repo/secrets/trusted/ai/new-app.yaml"
  grep -F 'sops:' "$repo/secrets/trusted/ai/new-app.yaml"

  touch $out
''
