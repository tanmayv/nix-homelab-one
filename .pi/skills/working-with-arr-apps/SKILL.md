---
name: working-with-arr-apps
description: Work with Prowlarr/Radarr/Lidarr/NZBGet via local APIs on dawnstar, including adding indexers and download clients safely.
allowed-tools: read edit write bash
---

# Working with arr apps

Use this skill when you need to automate Prowlarr, Radarr, Lidarr, or NZBGet on `dawnstar`.

## Read first

- `AGENTS.md`
- `homelab/ai-managed-module.nix`
- `homelab/ai-secrets.nix`

## Rules

- Prefer local API access on `127.0.0.1` from `dawnstar`.
- Do not put plaintext API keys into Nix files.
- If the user only wants a live app change, use the API directly and do not make it declarative.
- If they want persistence through rebuilds, add secret metadata in `homelab/ai-secrets.nix` and wire a bootstrap/service in `homelab/ai-managed-module.nix`.
- Check whether the target is an indexer (Prowlarr), a download client (NZBGet integration), or an application link (Prowlarr -> Radarr/Lidarr sync).

## Useful local endpoints

- Prowlarr UI: `http://127.0.0.1:9696`
- NZBGet UI/API: `http://127.0.0.1:6789`
- Prowlarr app API root: `/api/v1`
- Prowlarr runtime API key source: `http://127.0.0.1:9696/initialize.json`

Example to get the live Prowlarr API key:

```bash
curl -fsS http://127.0.0.1:9696/initialize.json | python -c 'import sys,json; print(json.load(sys.stdin)["apiKey"])'
```

## Prowlarr: add an indexer via API

Workflow:
1. Get Prowlarr API key from `initialize.json`
2. Read `/api/v1/appProfile` and pick an app profile id
3. Read `/api/v1/indexer/schema`
4. Select the desired schema entry by `name`
5. Fill required fields like `apiKey`
6. POST to `/api/v1/indexer`
7. Verify with GET `/api/v1/indexer`

### Example: add NZBgeek to Prowlarr

```bash
set -euo pipefail

PROWLARR_API=$(curl -fsS http://127.0.0.1:9696/initialize.json | \
  python -c 'import sys,json; print(json.load(sys.stdin)["apiKey"])')
NZBGEEK_KEY='replace-me'

python - <<'PY' "$PROWLARR_API" "$NZBGEEK_KEY"
import json, sys, urllib.request

prowlarr_api = sys.argv[1]
nzbgeek_key = sys.argv[2]
base = 'http://127.0.0.1:9696/api/v1'

def req(path, method='GET', payload=None):
    headers = {'X-Api-Key': prowlarr_api}
    data = None
    if payload is not None:
        headers['Content-Type'] = 'application/json'
        data = json.dumps(payload).encode()
    r = urllib.request.Request(base + path, data=data, headers=headers, method=method)
    with urllib.request.urlopen(r) as resp:
        body = resp.read().decode()
    return json.loads(body) if body else None

profiles = req('/appProfile')
profile_id = profiles[0]['id']

schema = req('/indexer/schema')
indexer = next(x for x in schema if x.get('name') == 'NZBgeek')
indexer['appProfileId'] = profile_id
indexer['enable'] = True

for field in indexer['fields']:
    if field['name'] == 'apiKey':
        field['value'] = nzbgeek_key
        break
else:
    raise RuntimeError('apiKey field not found')

created = req('/indexer', method='POST', payload=indexer)
print(json.dumps(created, indent=2))
PY
```

Verification:

```bash
PROWLARR_API=$(curl -fsS http://127.0.0.1:9696/initialize.json | python -c 'import sys,json; print(json.load(sys.stdin)["apiKey"])')
curl -fsS -H "X-Api-Key: $PROWLARR_API" http://127.0.0.1:9696/api/v1/indexer | python -m json.tool
```

## Example: NZBGet download client notes

NZBGet is not an indexer. It is a download client.

In this repo today:
- NZBGet listens on `127.0.0.1:6789`
- Published host: `nzbget.mundus.in`
- The local API uses HTTP basic auth

If you need to connect an arr app to NZBGet, use that app's `downloadClient` API flow instead of the indexer API flow:
- inspect `/downloadClient/schema`
- fill NZBGet host/port/auth fields
- set an app-appropriate category
- POST to `/downloadClient`

### Example: add NZBGet as the download client for Radarr, Lidarr, and Prowlarr

```bash
set -euo pipefail

NZBGET_PASSWORD='replace-me'

python - <<'PY' "$NZBGET_PASSWORD"
import json, sys, urllib.request

nzbget_password = sys.argv[1]
apps = [
    {
        'name': 'Radarr',
        'base': 'http://127.0.0.1:7878',
        'root': '/api/v3',
        'category_field': 'movieCategory',
        'category_value': 'Movies',
    },
    {
        'name': 'Lidarr',
        'base': 'http://127.0.0.1:8686',
        'root': '/api/v1',
        'category_field': 'musicCategory',
        'category_value': 'Music',
    },
    {
        'name': 'Prowlarr',
        'base': 'http://127.0.0.1:9696',
        'root': '/api/v1',
        'category_field': 'category',
        'category_value': 'Movies',
    },
]

def req(app, path, method='GET', payload=None):
    with urllib.request.urlopen(app['base'] + '/initialize.json') as r:
        api_key = json.load(r)['apiKey']
    headers = {'X-Api-Key': api_key}
    data = None
    if payload is not None:
        headers['Content-Type'] = 'application/json'
        data = json.dumps(payload).encode()
    r = urllib.request.Request(app['base'] + app['root'] + path, data=data, headers=headers, method=method)
    with urllib.request.urlopen(r) as resp:
        body = resp.read().decode()
    return json.loads(body) if body else None

for app in apps:
    existing = req(app, '/downloadclient')
    if any(c.get('implementation') == 'Nzbget' for c in existing):
        print(f"{app['name']}: NZBGet already present")
        continue

    schema = req(app, '/downloadclient/schema')
    client = next(x for x in schema if x.get('implementation') == 'Nzbget')
    client['enable'] = True
    client['name'] = 'NZBGet'

    for field in client['fields']:
        if field['name'] == 'host':
            field['value'] = '127.0.0.1'
        elif field['name'] == 'port':
            field['value'] = 6789
        elif field['name'] == 'useSsl':
            field['value'] = False
        elif field['name'] == 'username':
            field['value'] = 'nzbget'
        elif field['name'] == 'password':
            field['value'] = nzbget_password
        elif field['name'] == app['category_field']:
            field['value'] = app['category_value']

    created = req(app, '/downloadclient', method='POST', payload=client)
    print(f"{app['name']}: created NZBGet download client id={created.get('id')}")
PY
```

Notes:
- `Radarr` should usually use category `Movies`
- `Lidarr` should usually use category `Music`
- `Prowlarr` needs a fallback category that already exists in NZBGet; on this host `Movies` works
- If Prowlarr rejects a category, inspect NZBGet categories first and use an existing one

Verification:

```bash
python - <<'PY'
import json, urllib.request
apps = [
    ('Radarr','http://127.0.0.1:7878','/api/v3'),
    ('Lidarr','http://127.0.0.1:8686','/api/v1'),
    ('Prowlarr','http://127.0.0.1:9696','/api/v1'),
]
for name, base, root in apps:
    with urllib.request.urlopen(base + '/initialize.json') as r:
        api = json.load(r)['apiKey']
    req = urllib.request.Request(base + root + '/downloadclient', headers={'X-Api-Key': api})
    with urllib.request.urlopen(req) as r:
        print(name, json.load(r))
PY
```

## Example: add Prowlarr as the indexer source for Radarr and Lidarr

Use Prowlarr's `applications` API to connect it to Radarr/Lidarr so indexers sync from Prowlarr into the arr apps.

Workflow:
- inspect `/api/v1/applications`
- inspect `/api/v1/applications/schema`
- choose the `Radarr` or `Lidarr` implementation
- set `prowlarrUrl`, target app `baseUrl`, and target app `apiKey`
- POST to `/api/v1/applications`

Example:

```bash
set -euo pipefail

python - <<'PY'
import json, urllib.request

PROWLARR_API = 'replace-with-prowlarr-api-key'
apps = [
    {
        'name': 'Radarr',
        'baseUrl': 'http://127.0.0.1:7878',
        'apiKey': 'replace-with-radarr-api-key',
        'implementation': 'Radarr',
    },
    {
        'name': 'Lidarr',
        'baseUrl': 'http://127.0.0.1:8686',
        'apiKey': 'replace-with-lidarr-api-key',
        'implementation': 'Lidarr',
    },
]

base = 'http://127.0.0.1:9696/api/v1'

def req(path, method='GET', payload=None):
    headers = {'X-Api-Key': PROWLARR_API}
    data = None
    if payload is not None:
        headers['Content-Type'] = 'application/json'
        data = json.dumps(payload).encode()
    r = urllib.request.Request(base + path, headers=headers, data=data, method=method)
    with urllib.request.urlopen(r) as resp:
        body = resp.read().decode()
    return json.loads(body) if body else None

existing = req('/applications')
schema = req('/applications/schema')

for app in apps:
    if any(x.get('implementation') == app['implementation'] for x in existing):
        print(f"{app['name']}: already present")
        continue

    obj = next(x for x in schema if x.get('implementation') == app['implementation'])
    obj['name'] = app['name']
    obj['enable'] = True

    for field in obj['fields']:
        if field['name'] == 'prowlarrUrl':
            field['value'] = 'http://127.0.0.1:9696'
        elif field['name'] == 'baseUrl':
            field['value'] = app['baseUrl']
        elif field['name'] == 'apiKey':
            field['value'] = app['apiKey']

    created = req('/applications', method='POST', payload=obj)
    print(f"{app['name']}: created application link id={created.get('id')}")
PY
```

Verification:

```bash
PROWLARR_API=$(curl -fsS http://127.0.0.1:9696/initialize.json | python -c 'import sys,json; print(json.load(sys.stdin)["apiKey"])')
curl -fsS -H "X-Api-Key: $PROWLARR_API" http://127.0.0.1:9696/api/v1/applications | python -m json.tool
```

Notes:
- This is how you make Prowlarr sync indexers into Radarr/Lidarr
- Use loopback URLs on `dawnstar` when all apps run locally
- Radarr's `initialize.json` may redirect to login; if so, use its known API key from app config/UI instead of relying on that endpoint

## Common fix: Radarr/Lidarr cannot see NZBGet completed paths

Typical health errors:
- `Radarr`: cannot see `/var/lib/nzbget/downloads/completed/Movies`
- `Lidarr`: cannot see `/var/lib/nzbget/downloads/completed/Music`

Common causes:
- category directories do not exist yet
- NZBGet completed paths exist but the arr app still needs a matching remote path mapping
- permissions/traversal on parent directories are too strict

### What to check

```bash
namei -l /var/lib/nzbget/downloads/completed /var/lib/nzbget/downloads/completed/Movies /var/lib/nzbget/downloads/completed/Music
ls -ld /var/lib/nzbget /var/lib/nzbget/downloads /var/lib/nzbget/downloads/completed /var/lib/nzbget/downloads/completed/Movies /var/lib/nzbget/downloads/completed/Music
```

### Live fix approach

1. Ensure category directories exist:
- `/var/lib/nzbget/downloads/completed/Movies`
- `/var/lib/nzbget/downloads/completed/Music`

2. Add remote path mappings in Radarr/Lidarr.

Example:

```bash
python - <<'PY'
import json, urllib.request
apps = [
    ('Radarr', 'http://127.0.0.1:7878/api/v3', 'replace-radarr-api-key', 'Movies'),
    ('Lidarr', 'http://127.0.0.1:8686/api/v1', 'replace-lidarr-api-key', 'Music'),
]
for name, base, api, cat in apps:
    payload = {
        'host': '127.0.0.1',
        'remotePath': f'/var/lib/nzbget/downloads/completed/{cat}',
        'localPath': f'/var/lib/nzbget/downloads/completed/{cat}',
    }
    req = urllib.request.Request(
        base + '/remotepathmapping',
        data=json.dumps(payload).encode(),
        headers={'X-Api-Key': api, 'Content-Type': 'application/json'},
        method='POST',
    )
    with urllib.request.urlopen(req) as r:
        print(name, r.read().decode())
PY
```

If Radarr still reports the error, also add mappings for both hosts and the parent completed path, because some app/client combinations compare `127.0.0.1` vs `localhost` or validate against the parent path:
- host `127.0.0.1` + `/var/lib/nzbget/downloads/completed`
- host `localhost` + `/var/lib/nzbget/downloads/completed`
- host `localhost` + `/var/lib/nzbget/downloads/completed/Movies`

### Declarative repo-side mitigation

If you want the category directories to survive rebuilds cleanly, create them from Nix in the NZBGet service lifecycle, for example by adding a `postStart` that ensures:
- `/var/lib/nzbget/downloads/completed/Movies`
- `/var/lib/nzbget/downloads/completed/Music`

### Verify the fix

```bash
curl -fsS -H "X-Api-Key: $RADARR_API" http://127.0.0.1:7878/api/v3/health | python -m json.tool
curl -fsS -H "X-Api-Key: $LIDARR_API" http://127.0.0.1:8686/api/v1/health | python -m json.tool
```

Expected result:
- the `RemotePathMappingCheck` error disappears

## Safety notes

- Prefer environment variables for secret values to avoid shell history leaks.
- Never commit plaintext keys.
- For declarative persistence, add a secret request and use SOPS-managed values.
- If you create new secret files under `secrets/**`, `git add` them before flake-based validation.

## Validation

For live-only app changes:
- verify with the corresponding GET API call
- optionally test from the app UI

For repo changes:

```bash
./scripts/check-ai-boundaries.sh
nix flake check
```

## Summary checklist

When done, report:
- which app was changed
- whether the change was live-only or declarative
- any hostnames/ports involved
- whether a secret request or encrypted secret file was added
