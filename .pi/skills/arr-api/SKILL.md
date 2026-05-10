---
name: arr-api
description: Interact safely with Radarr, Lidarr, Prowlarr, and NZBGet APIs on dawnstar, including API key discovery, searches, queue checks, imports, monitoring, and download-client troubleshooting.
allowed-tools: read bash edit write
---

# Arr API operations

Use this skill when asked to inspect, configure, queue, search, import, or troubleshoot the Arr stack through local APIs on `dawnstar`.

## Scope

Apps and local endpoints:

- Radarr: `http://127.0.0.1:7878/api/v3`
- Lidarr: `http://127.0.0.1:8686/api/v1`
- Prowlarr: `http://127.0.0.1:9696/api/v1`
- NZBGet: `http://127.0.0.1:6789`

Prefer live API changes unless the user explicitly asks for declarative/persistent Nix config.

## Safety rules

- Never commit plaintext API keys, passwords, or provider tokens.
- Do not paste real API keys into repo files or skill examples.
- Prefer local loopback APIs on `127.0.0.1`.
- Before queueing downloads, confirm the target title/artist/album when lookup results are ambiguous.
- Root folders must be final library paths, not download-completed paths:
  - Radarr movies: `/mnt/nas/media/Movies`
  - Lidarr music: `/mnt/nas/media/Music`
- NZBGet completed paths should be remote path mappings/download-client categories, not Arr root folders.

## Getting API keys

Radarr/Lidarr store API keys in XML config files:

```bash
sudo python - <<'PY'
import xml.etree.ElementTree as ET
for name, path in [
    ('radarr', '/var/lib/radarr/config.xml'),
    ('lidarr', '/var/lib/lidarr/config.xml'),
]:
    print(name, ET.parse(path).getroot().findtext('ApiKey'))
PY
```

Prowlarr API key is available from initialize JSON:

```bash
curl -fsS http://127.0.0.1:9696/initialize.json \
  | python -c 'import sys,json; print(json.load(sys.stdin)["apiKey"])'
```

Set shell variables for ad-hoc work:

```bash
RADARR_API='replace-me'
LIDARR_API='replace-me'
PROWLARR_API='replace-me'
RADARR='http://127.0.0.1:7878/api/v3'
LIDARR='http://127.0.0.1:8686/api/v1'
PROWLARR='http://127.0.0.1:9696/api/v1'
```

## Generic Python request helper

Use this pattern for non-trivial changes:

```bash
python - <<'PY'
import json, urllib.request
api = 'replace-me'
base = 'http://127.0.0.1:8686/api/v1'
headers = {'X-Api-Key': api}

def req(path, method='GET', payload=None):
    h = dict(headers)
    data = None
    if payload is not None:
        h['Content-Type'] = 'application/json'
        data = json.dumps(payload).encode()
    with urllib.request.urlopen(
        urllib.request.Request(base + path, headers=h, data=data, method=method),
        timeout=120,
    ) as r:
        body = r.read().decode()
    return json.loads(body) if body else None

print(req('/system/status'))
PY
```

## Common checks

Health:

```bash
curl -fsS -H "X-Api-Key: $RADARR_API" "$RADARR/health" | python -m json.tool
curl -fsS -H "X-Api-Key: $LIDARR_API" "$LIDARR/health" | python -m json.tool
```

Queues:

```bash
curl -fsS -H "X-Api-Key: $RADARR_API" "$RADARR/queue" | python -m json.tool
curl -fsS -H "X-Api-Key: $LIDARR_API" "$LIDARR/queue" | python -m json.tool
```

Root folders:

```bash
curl -fsS -H "X-Api-Key: $RADARR_API" "$RADARR/rootfolder" | python -m json.tool
curl -fsS -H "X-Api-Key: $LIDARR_API" "$LIDARR/rootfolder" | python -m json.tool
```

## Radarr: add/search a movie

Default movie profile on this host should be profile `4` (`HD-1080p (<20GB, no Remux)`) unless the user asks otherwise.

```bash
python - <<'PY'
import json, urllib.parse, urllib.request
api = 'replace-me'
base = 'http://127.0.0.1:7878/api/v3'
term = 'Requiem for a Dream'
root = '/mnt/nas/media/Movies'
quality_profile_id = 4
h = {'X-Api-Key': api}

def req(path, method='GET', payload=None):
    headers = dict(h)
    data = None
    if payload is not None:
        headers['Content-Type'] = 'application/json'
        data = json.dumps(payload).encode()
    with urllib.request.urlopen(urllib.request.Request(base + path, headers=headers, data=data, method=method)) as r:
        body = r.read().decode()
    return json.loads(body) if body else None

results = req('/movie/lookup?term=' + urllib.parse.quote(term))
movie = results[0]
movie['qualityProfileId'] = quality_profile_id
movie['rootFolderPath'] = root
movie['path'] = f"{root}/{movie['title']} ({movie['year']})"
movie['monitored'] = True
movie['minimumAvailability'] = 'released'
movie['addOptions'] = {'searchForMovie': True}
print(json.dumps(req('/movie', method='POST', payload=movie), indent=2))
PY
```

## Lidarr: monitor exactly one album and search it

Use this when the user wants only a specific album monitored for an existing artist.

```bash
python - <<'PY'
import json, urllib.request
api = 'replace-me'
base = 'http://127.0.0.1:8686/api/v1'
artist_name = 'Michael Jackson'
target_album = 'Dangerous'
h = {'X-Api-Key': api}

def req(path, method='GET', payload=None):
    headers = dict(h)
    data = None
    if payload is not None:
        headers['Content-Type'] = 'application/json'
        data = json.dumps(payload).encode()
    with urllib.request.urlopen(urllib.request.Request(base + path, headers=headers, data=data, method=method)) as r:
        body = r.read().decode()
    return json.loads(body) if body else None

artist = next(a for a in req('/artist') if a['artistName'].lower() == artist_name.lower())
artist['monitored'] = True
artist['monitorNewItems'] = 'none'
req('/artist/' + str(artist['id']), method='PUT', payload=artist)

album_id = None
for album in req('/album?artistId=' + str(artist['id'])):
    should_monitor = album['title'].lower() == target_album.lower()
    if should_monitor:
        album_id = album['id']
    if album.get('monitored') != should_monitor:
        album['monitored'] = should_monitor
        req('/album/' + str(album['id']), method='PUT', payload=album)

if album_id is None:
    raise SystemExit('target album not found')
print(req('/command', method='POST', payload={'name': 'AlbumSearch', 'albumIds': [album_id]}))
PY
```

## Lidarr: file naming and album folders

For imports to land as `<Artist>/<Album (Year)>/<track>`, Lidarr naming should include an album folder:

```bash
python - <<'PY'
import json, urllib.request
api = 'replace-me'
base = 'http://127.0.0.1:8686/api/v1'
h = {'X-Api-Key': api}

def req(path, method='GET', payload=None):
    headers = dict(h)
    data = None
    if payload is not None:
        headers['Content-Type'] = 'application/json'
        data = json.dumps(payload).encode()
    with urllib.request.urlopen(urllib.request.Request(base + path, headers=headers, data=data, method=method)) as r:
        body = r.read().decode()
    return json.loads(body) if body else None

n = req('/config/naming')
n['renameTracks'] = True
n['standardTrackFormat'] = '{Album Title} ({Release Year})/{track:00} - {Track Title}'
n['multiDiscTrackFormat'] = '{Album Title} ({Release Year})/{Medium Format} {medium:00}/{track:00} - {Track Title}'
print(req('/config/naming/' + str(n['id']), method='PUT', payload=n))
PY
```

To rename already-imported files:

```bash
curl -fsS -H "X-Api-Key: $LIDARR_API" "$LIDARR/rename?artistId=1" | python -m json.tool
curl -fsS -X POST -H "X-Api-Key: $LIDARR_API" -H 'Content-Type: application/json' \
  "$LIDARR/command" \
  -d '{"name":"RenameFiles","artistId":1,"files":[123,456]}'
```

## Lidarr: manual import / manual move fallback

First inspect candidates:

```bash
curl -fsS -H "X-Api-Key: $LIDARR_API" \
  "$LIDARR/manualimport?downloadId=<download-id>" | python -m json.tool
```

If Lidarr refuses an otherwise acceptable partial/special release, and the user explicitly wants to keep it, move files manually to the final library folder and rescan the artist:

```bash
mkdir -p '/mnt/nas/media/Music/<Artist>/<Album (Year)>'
mv -n '/var/lib/nzbget/downloads/completed/Music/<download>/'* \
  '/mnt/nas/media/Music/<Artist>/<Album (Year)>/'

curl -fsS -X POST -H "X-Api-Key: $LIDARR_API" -H 'Content-Type: application/json' \
  "$LIDARR/command" \
  -d '{"name":"RescanFolders","artistIds":[1]}'
```

Then verify:

```bash
curl -fsS -H "X-Api-Key: $LIDARR_API" "$LIDARR/trackFile?albumId=<id>" | python -m json.tool
```

## Unmonitor albums

```bash
python - <<'PY'
import json, urllib.request
api = 'replace-me'
base = 'http://127.0.0.1:8686/api/v1'
album_ids = [8, 11]
h = {'X-Api-Key': api}

def req(path, method='GET', payload=None):
    headers = dict(h)
    data = None
    if payload is not None:
        headers['Content-Type'] = 'application/json'
        data = json.dumps(payload).encode()
    with urllib.request.urlopen(urllib.request.Request(base + path, headers=headers, data=data, method=method)) as r:
        body = r.read().decode()
    return json.loads(body) if body else None

for album_id in album_ids:
    album = req('/album/' + str(album_id))
    album['monitored'] = False
    updated = req('/album/' + str(album_id), method='PUT', payload=album)
    print(updated['id'], updated['title'], updated['monitored'])
PY
```

## Remote path mappings for NZBGet

If health says Radarr/Lidarr cannot see NZBGet completed paths, add remote path mappings. Keep root folders pointed at the NAS library, not NZBGet completed.

```bash
curl -fsS -X POST -H "X-Api-Key: $RADARR_API" -H 'Content-Type: application/json' \
  "$RADARR/remotepathmapping" \
  -d '{"host":"127.0.0.1","remotePath":"/var/lib/nzbget/downloads/completed/Movies","localPath":"/var/lib/nzbget/downloads/completed/Movies"}'

curl -fsS -X POST -H "X-Api-Key: $LIDARR_API" -H 'Content-Type: application/json' \
  "$LIDARR/remotepathmapping" \
  -d '{"host":"127.0.0.1","remotePath":"/var/lib/nzbget/downloads/completed/Music","localPath":"/var/lib/nzbget/downloads/completed/Music"}'
```

Also ensure category directories exist:

```bash
sudo install -d -o nzbget -g media_users -m 2775 \
  /var/lib/nzbget/downloads/completed/Movies \
  /var/lib/nzbget/downloads/completed/Music
```

## NZBGet checks

Service/logs:

```bash
systemctl status nzbget --no-pager -l
journalctl -u nzbget --no-pager -n 120
```

If NZBGet is active but downloads are paused, check UI/API and daemon logs. On this host NZBGet uses basic auth; get credentials from live config only, never commit them.

## Reporting checklist

When done, report:

- app(s) touched
- whether the change was live-only or repo/declarative
- item(s) queued/imported/unmonitored
- final library paths under `/mnt/nas/media/...`
- any queue/import failures still present
