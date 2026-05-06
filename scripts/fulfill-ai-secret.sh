#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
  echo "Usage: $0 <secret-name> [value]" >&2
  exit 2
fi

secret_name="$1"
secret_value="${2-}"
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

request_json="$(nix eval --json --impure --expr "$expr")"
app_name="$(printf '%s' "$request_json" | python3 -c 'import json,sys; print(json.load(sys.stdin)["app"])')"
key_name="$(printf '%s' "$request_json" | python3 -c 'import json,sys; data=json.load(sys.stdin); print(data.get("key") or "")')"
secret_file="$secrets_dir/${app_name}.yaml"

mkdir -p "$secrets_dir"

if [ -z "$secret_value" ]; then
  read -rsp "Secret value for ${secret_name}: " secret_value
  echo
fi

if [ ! -f "$secret_file" ]; then
  echo "Creating $secret_file"
  printf '{}\n' > "$secret_file"
fi

sudo --preserve-env=secret_value env \
  secret_value="$secret_value" \
  SOPS_AGE_KEY_FILE=/run/secrets.d/age-keys.txt \
  nix shell nixpkgs#sops -c \
  sops set "$secret_file" "[\"${key_name}\"]" '"'"$secret_value"'"'

echo "Updated $secret_file key $key_name"
