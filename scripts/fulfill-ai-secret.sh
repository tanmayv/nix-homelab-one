#!/run/current-system/sw/bin/bash
set -euo pipefail

NIX_BIN="${NIX_BIN:-/run/current-system/sw/bin/nix}"
PYTHON_BIN="${PYTHON_BIN:-/run/current-system/sw/bin/python3}"
AWK_BIN="${AWK_BIN:-/run/current-system/sw/bin/awk}"
SUDO_BIN="${SUDO_BIN:-/run/current-system/sw/bin/sudo}"
GIT_BIN="${GIT_BIN:-/run/current-system/sw/bin/git}"

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
  echo "Usage: $0 <secret-name> [value|--stdin]" >&2
  exit 2
fi

secret_name="$1"
secret_value=""
secret_source="prompt"

if [ "${2-}" = "--stdin" ]; then
  secret_value="$(cat)"
  secret_source="stdin"
elif [ "$#" -eq 2 ]; then
  secret_value="$2"
  secret_source="arg"
fi

repo_root="$(cd -- "$(dirname -- "$0")/.." && pwd)"
requests_file="$repo_root/homelab/ai-secrets.nix"
secrets_dir="$repo_root/secrets/trusted/ai"

expr=$(cat <<NIX
let
  reqs = (import ${requests_file}).requests;
in
  if builtins.hasAttr "${secret_name}" reqs
  then reqs."${secret_name}"
  else throw "unknown AI secret request: ${secret_name}"
NIX
)

request_json="$($NIX_BIN eval --json --impure --expr "$expr")"
app_name="$(printf '%s' "$request_json" | "$PYTHON_BIN" -c 'import json,sys; print(json.load(sys.stdin)["app"])')"
key_name="$(printf '%s' "$request_json" | "$PYTHON_BIN" -c 'import json,sys; data=json.load(sys.stdin); print(data.get("key") or "")')"
secret_file="$secrets_dir/${app_name}.yaml"

mkdir -p "$secrets_dir"

if [ "$secret_source" = "prompt" ]; then
  read -rsp "Secret value for ${secret_name}: " secret_value
  echo
fi

created_secret_file=0
if [ ! -f "$secret_file" ]; then
  created_secret_file=1
  echo "Creating encrypted $secret_file"
  printf '{}\n' > "$secret_file"

  # `sops set` requires an existing SOPS metadata block. For new per-app
  # files, initialize an encrypted YAML document first. Do this with the
  # trusted age recipients explicitly instead of relying on the full .sops.yaml
  # creation rule, because the rule also includes a PGP recipient that may not
  # be available in root's keyring on headless hosts.
  trusted_age_recipients="$($AWK_BIN '
    /&master_key|&trusted_host_key|&dawnstar_host_ssh_key|&vps_host_ssh_key/ {
      if (recips != "") recips = recips ",";
      recips = recips $3;
    }
    END { print recips }
  ' "$repo_root/.sops.yaml")"
  if [ -z "$trusted_age_recipients" ]; then
    echo "failed to derive trusted age recipients from $repo_root/.sops.yaml" >&2
    exit 1
  fi

  if [ "$(id -u)" -eq 0 ]; then
    env SOPS_AGE_KEY_FILE=/run/secrets.d/age-keys.txt \
      "$NIX_BIN" shell nixpkgs#sops -c \
      sops encrypt --age "$trusted_age_recipients" --filename-override "secrets/trusted/ai/${app_name}.yaml" --in-place "$secret_file"
  else
    "$SUDO_BIN" env SOPS_AGE_KEY_FILE=/run/secrets.d/age-keys.txt \
      "$NIX_BIN" shell nixpkgs#sops -c \
      sops encrypt --age "$trusted_age_recipients" --filename-override "secrets/trusted/ai/${app_name}.yaml" --in-place "$secret_file"
  fi
fi

if [ "$created_secret_file" -eq 1 ] && [ -x "$GIT_BIN" ] && [ -d "$repo_root/.git" ]; then
  # Flake evaluation ignores brand-new untracked files. Mark new encrypted
  # secret files as intent-to-add so a subsequent deploy from the dirty tree
  # sees the file without staging secret contents into the index.
  "$GIT_BIN" -C "$repo_root" add -N "$secret_file" || true
fi

secret_value_json="$(SECRET_VALUE="$secret_value" "$PYTHON_BIN" - <<'PY'
import json
import os
print(json.dumps(os.environ["SECRET_VALUE"]))
PY
)"

if [ "$(id -u)" -eq 0 ]; then
  env \
    SOPS_AGE_KEY_FILE=/run/secrets.d/age-keys.txt \
    "$NIX_BIN" shell nixpkgs#sops -c \
    sops set "$secret_file" "[\"${key_name}\"]" "$secret_value_json"
else
  "$SUDO_BIN" env \
    SOPS_AGE_KEY_FILE=/run/secrets.d/age-keys.txt \
    "$NIX_BIN" shell nixpkgs#sops -c \
    sops set "$secret_file" "[\"${key_name}\"]" "$secret_value_json"
fi

echo "Updated $secret_file key $key_name"
