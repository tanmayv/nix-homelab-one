---
name: download-music-albums
description: Add an artist/album to Lidarr on dawnstar and trigger a search/download through Prowlarr and NZBGet.
allowed-tools: read edit write bash
---

# Download music albums

Use this skill when asked to queue or download an album through the homelab music stack.

## Read first

- `AGENTS.md`
- `/home/tanmay/nix-homelab-config/.pi/skills/working-with-arr-apps/SKILL.md`

## Goal

Queue an album in `Lidarr`, let `Prowlarr` provide indexers, and send the release to `NZBGet`.

## Local services

- Lidarr: `http://127.0.0.1:8686`
- Prowlarr: `http://127.0.0.1:9696`
- NZBGet: `http://127.0.0.1:6789`
- Lidarr API root: `/api/v1`

## Workflow

1. Get or use the Lidarr API key.
2. Check `qualityprofile` and `metadataProfile`.
3. Check `rootfolder`.
4. Look up the artist with `/artist/lookup?term=...`.
5. Add the artist to Lidarr if missing.
6. Query `/album?artistId=...` and find the target album.
7. Trigger album search.
8. Verify via:
   - `/command`
   - `/queue`
   - NZBGet queue/status if needed

Important:
- Lidarr can only import into destinations that are under a configured Lidarr root folder.
- If Lidarr reports `Destination folder ... is not in a Root Folder`, add the destination path as a root folder first.
- This can matter both for the library path (for example `/mnt/nas/media/Music`) and, in stubborn import cases, the NZBGet completed music path (for example `/var/lib/nzbget/downloads/completed/Music`).

## Example: add Michael Jackson and search for Thriller

```bash
set -euo pipefail

LIDARR_API='replace-me'
BASE='http://127.0.0.1:8686/api/v1'
ROOT='/mnt/nas/media/Music'
ARTIST='Michael Jackson'
ALBUM='Thriller'
QUALITY_PROFILE_ID=1
METADATA_PROFILE_ID=1

lookup=$(mktemp)
curl -fsS -H "X-Api-Key: $LIDARR_API" "$BASE/artist/lookup?term=Michael%20Jackson" > "$lookup"

python - <<'PY' "$lookup" "$LIDARR_API" "$BASE" "$ROOT" "$QUALITY_PROFILE_ID" "$METADATA_PROFILE_ID"
import sys, json, urllib.request
artist = json.load(open(sys.argv[1]))
if isinstance(artist, list):
    artist = artist[0]
artist['qualityProfileId'] = int(sys.argv[5])
artist['metadataProfileId'] = int(sys.argv[6])
artist['rootFolderPath'] = sys.argv[4]
artist['path'] = f"{sys.argv[4]}/{artist['artistName']}"
artist['monitored'] = True
artist['monitorNewItems'] = 'all'
artist['addOptions'] = {'searchForMissingAlbums': False}
req = urllib.request.Request(
    sys.argv[3] + '/artist',
    data=json.dumps(artist).encode(),
    headers={'X-Api-Key': sys.argv[2], 'Content-Type': 'application/json'},
    method='POST',
)
with urllib.request.urlopen(req) as r:
    print(r.read().decode())
PY
```

Then find the album and search it:

```bash
curl -fsS -H "X-Api-Key: $LIDARR_API" "$BASE/album?artistId=1" | python -m json.tool
```

Example search command for album id `12` (`Thriller`):

```bash
curl -fsS -X POST -H "X-Api-Key: $LIDARR_API" -H 'Content-Type: application/json' \
  "$BASE/command" \
  -d '{"name":"AlbumSearch","albumIds":[12]}'
```

## Root folder note

Check current root folders:

```bash
curl -fsS -H "X-Api-Key: $LIDARR_API" "$BASE/rootfolder" | python -m json.tool
```

If needed, add a root folder:

```bash
curl -fsS -X POST -H "X-Api-Key: $LIDARR_API" -H 'Content-Type: application/json' \
  "$BASE/rootfolder" \
  -d '{
    "name":"Music",
    "path":"/mnt/nas/media/Music",
    "defaultMetadataProfileId":1,
    "defaultQualityProfileId":1,
    "defaultMonitorOption":"all",
    "defaultNewItemMonitorOption":"all",
    "defaultTags":[]
  }'
```

If import still fails with `not in a Root Folder`, you may also need to add the completed download path used during import, for example:

```bash
curl -fsS -X POST -H "X-Api-Key: $LIDARR_API" -H 'Content-Type: application/json' \
  "$BASE/rootfolder" \
  -d '{
    "name":"NZBGet Music Completed",
    "path":"/var/lib/nzbget/downloads/completed/Music",
    "defaultMetadataProfileId":1,
    "defaultQualityProfileId":1,
    "defaultMonitorOption":"all",
    "defaultNewItemMonitorOption":"all",
    "defaultTags":[]
  }'
```

## Verification

```bash
curl -fsS -H "X-Api-Key: $LIDARR_API" "$BASE/queue" | python -m json.tool
curl -fsS -H "X-Api-Key: $LIDARR_API" "$BASE/command" | python -m json.tool
```

If the item is queued in Lidarr but not downloading, check whether NZBGet is paused.

## Notes

- This is usually a live-only app action, not a repo change.
- Be careful to pick the right artist and album.
- If `rootfolder` is empty, add the library path before expecting imports to work.
- Lidarr imports can fail even when downloads succeed if the destination path is not under a configured root folder.
- Report whether the artist was added, the album search was triggered, and the release was queued successfully.
