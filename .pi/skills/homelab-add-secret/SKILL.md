---
name: homelab-add-secret
description: Add a new homelab secret request and, when explicitly authorized, create or update the corresponding SOPS-encrypted secret file.
allowed-tools: read edit write bash
---

# Homelab Add Secret

Use this skill when the task is to add or update a secret for this repo.

## Read first

Always read:
- `AGENTS.md`
- `homelab/ai-secrets.nix`
- `core/secrets-interface.nix`
- `.sops.yaml`

If the secret is tied to a specific service, also read the file that consumes it.

## Default write boundary

By default, only edit:
- `homelab/ai-secrets.nix`

Do not edit or create secret value files under `secrets/**` unless the user explicitly asks you to create/update the secret value on their behalf.

## Two modes

### 1) Metadata-only mode

Use this by default.

Add a request under `homelab/ai-secrets.nix` like:

```nix
requests.my-app-api-key = {
  app = "my-app";
  key = "api_key";
  owner = "my-app";
  group = "my-app";
  mode = "0400";
  path = "/run/secrets/my-app-api-key";
  restartUnits = [ "my-app.service" ];
};
```

Rules:
- `app` determines the SOPS file: `secrets/trusted/ai/<app>.yaml`
- `key` is the YAML key inside that file
- Prefer `/run/secrets/<request-name>` for `path`
- Set `owner/group/mode` to the least privilege needed
- Use `restartUnits` or `reloadUnits` for services that need to pick up changes
- Never store plaintext secret values in Nix

### 2) Secret-value mode

Only do this if the user explicitly authorizes you to create/update the secret value.

Target file:
- `secrets/trusted/ai/<app>.yaml`

Preferred command when the encrypted file already exists:

```bash
sudo env SOPS_AGE_KEY_FILE=/run/secrets.d/age-keys.txt \
  nix shell nixpkgs#sops -c \
  sops set secrets/trusted/ai/<app>.yaml '["<key>"]' '"<value>"'
```

For real secrets, prefer passing the value through an environment variable so it is not saved in shell history:

```bash
read -rs SECRET_VALUE
sudo --preserve-env=SECRET_VALUE env SOPS_AGE_KEY_FILE=/run/secrets.d/age-keys.txt \
  nix shell nixpkgs#sops -c \
  sops set secrets/trusted/ai/<app>.yaml '["<key>"]' '"'"$SECRET_VALUE"'"'
unset SECRET_VALUE
```

If the encrypted file does not exist yet, `sops set` may fail. Create a temporary plaintext YAML file, encrypt it, then remove the temporary file. In this repo, automation may not have the YubiKey/PGP public key available, so use the age recipients from `.sops.yaml` explicitly instead of relying on the full `creation_rules` PGP group:

```bash
set -euo pipefail
umask 077
plain=$(mktemp)
out=$(mktemp)
cleanup() { rm -f "$plain" "$out"; unset SECRET_VALUE; }
trap cleanup EXIT

# Put exactly one YAML scalar into the temp file. Use json.dumps to quote safely.
export SECRET_VALUE
python - <<'PY' > "$plain"
import json, os
print("<key>: " + json.dumps(os.environ["SECRET_VALUE"]))
PY

sudo env SOPS_AGE_KEY_FILE=/run/secrets.d/age-keys.txt \
  nix shell nixpkgs#sops -c \
  sops \
    --age age1fsj64m43lpl3usvgvy3ruh6xuzfwc508ftuqtf048wn7ea8nnqpqffmzql,age1p8cra5qc7m0swhc93r08ug08v3zxpkyyt6x6slg3jzlf4lkd3ufqf4tc7l,age1r9r0hrepqjd8ehpe6qmnklt3haxqn0p4sg648cn7fx3844lc65tsyl0qjm,age19kmsylcxqj62j5283fsyf29c7fncptkdfze5frjzc55fh3rl5deq6z6le4 \
    --filename-override secrets/trusted/ai/<app>.yaml \
    --encrypt "$plain" > "$out"

install -m 0644 "$out" secrets/trusted/ai/<app>.yaml
git add secrets/trusted/ai/<app>.yaml
```

Important:
- If the file does not exist yet, create it first in a way SOPS can encrypt.
- Do not print plaintext secrets back to the user unless they explicitly supplied and requested it.
- Avoid shell history leaks; prefer environment variables.
- If the user already pasted the secret into the chat and explicitly authorizes storing it, it is acceptable to use it directly, but do not echo it back in summaries.
- If SOPS errors with `No public key` for the YubiKey/PGP recipient, retry with explicit `--age ...` recipients as shown above.
- Always `git add secrets/trusted/ai/<app>.yaml` for newly created encrypted files so flake evaluation can see them.

## Validation

After metadata changes:

```bash
nix flake check
nix eval --json .#nixosConfigurations.dawnstar.config.homelab.aiSecrets.pending
```

Interpretation:
- pending contains the secret name => metadata exists but the encrypted SOPS file is missing or not tracked by the flake evaluation
- pending is `[]` => all encrypted files for requested secrets are present to evaluation

If a newly created secret file exists but pending is still non-empty, ensure the file is tracked by git:

```bash
git add secrets/trusted/ai/<app>.yaml
```

Then re-check. If the repo is dirty or flake path behavior is surprising, `nix flake check` is often the most reliable validation because it evaluates the Git-indexed flake inputs.

This is important: newly created files that are not `git add`ed may not be included in flake evaluation from the git repo, so builds/deploys can still behave as if the secret file does not exist.

## Recommended workflow

1. Identify the consuming service and runtime path.
2. Add or update `homelab/ai-secrets.nix`.
3. If explicitly authorized, create/update `secrets/trusted/ai/<app>.yaml` with SOPS.
4. Run validation commands.
5. If the secret change needs to be applied without sudo, prefer the control plane HTTP API to trigger deployd:

```bash
curl -X POST http://127.0.0.1:9080/api/deployd/deploy \
  -H 'content-type: application/json' \
  -d '{}'
```

Or explicitly:

```bash
curl -X POST http://127.0.0.1:9080/api/deployd/deploy \
  -H 'content-type: application/json' \
  -d '{"flake":"/home/tanmay/nix-homelab-config","host":"dawnstar"}'
```

Use this when direct `homelab-deployd request ...` access is blocked by socket permissions.

6. Summarize:
   - files changed
   - secret request name
   - runtime path
   - affected restart/reload units
   - whether the encrypted secret file was also created/updated

## Example: Forgejo admin bootstrap password

Metadata:

```nix
requests.forgejo-initial-admin-password = {
  app = "forgejo";
  key = "tanmay_user_password";
  owner = "root";
  group = "root";
  mode = "0400";
  path = "/run/secrets/forgejo-initial-admin-password";
  restartUnits = [ "forgejo-bootstrap-admin.service" ];
};
```

Value file:
- `secrets/trusted/ai/forgejo.yaml`
- key: `tanmay_user_password`

## Notes

- `core/secrets-interface.nix` maps requests to `sops.secrets` only when the SOPS file exists.
- This repo’s trusted secret files use `.sops.yaml` creation rules.
- Secret creation can fail if required PGP material is unavailable; if so, prefer age recipients or the host age key workflow described in `AGENTS.md`.
- New encrypted secret files may need `git add` before flake evaluation and deploys can see them.
- For non-sudo deploys after secret changes, use the control plane HTTP API on `127.0.0.1:9080`.
