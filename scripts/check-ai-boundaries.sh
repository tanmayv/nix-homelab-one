#!/usr/bin/env bash
set -euo pipefail

repo_root="$(git rev-parse --show-toplevel 2>/dev/null || true)"
if [[ -z "$repo_root" ]]; then
  echo "error: not inside a git repository" >&2
  exit 2
fi

cd "$repo_root"

allowed_files=(
  "homelab/ai-managed-module.nix"
  "homelab/ai-secrets.nix"
)

is_allowed() {
  local path="$1"
  local allowed
  for allowed in "${allowed_files[@]}"; do
    [[ "$path" == "$allowed" ]] && return 0
  done
  return 1
}

mapfile -t tracked_changes < <(git diff --name-only HEAD --)
mapfile -t untracked_changes < <(git ls-files --others --exclude-standard)

all_changes=()
if ((${#tracked_changes[@]} > 0)); then
  all_changes+=("${tracked_changes[@]}")
fi
if ((${#untracked_changes[@]} > 0)); then
  all_changes+=("${untracked_changes[@]}")
fi

if ((${#all_changes[@]} == 0)); then
  echo "check-ai-boundaries: no working tree changes"
else
  disallowed=()
  for path in "${all_changes[@]}"; do
    [[ -z "$path" ]] && continue
    if ! is_allowed "$path"; then
      disallowed+=("$path")
    fi
  done

  if ((${#disallowed[@]} > 0)); then
    echo "check-ai-boundaries: found changes outside AI-managed files:" >&2
    printf '  %s\n' "${disallowed[@]}" >&2
    exit 1
  fi
fi

if [[ -f homelab/ai-managed-module.nix ]]; then
  if rg -n '^\s*(networking\.|homelab\.(firewall|router|wireguard|deployd)\.)' homelab/ai-managed-module.nix >/dev/null; then
    echo "check-ai-boundaries: forbidden namespace found in homelab/ai-managed-module.nix" >&2
    rg -n '^\s*(networking\.|homelab\.(firewall|router|wireguard|deployd)\.)' homelab/ai-managed-module.nix >&2 || true
    exit 1
  fi
fi

echo "check-ai-boundaries: OK"
