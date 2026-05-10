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

Queue an album in `Lidarr`, let `Prowlarr` provide indexers, send the release to `NZBGet`, and after import use `beet-nas` to add/repair MusicBrainz-style tags on the album files in the NAS library.

## Local services

- Lidarr: `http://127.0.0.1:8686`
- Prowlarr: `http://127.0.0.1:9696`
- NZBGet: `http://127.0.0.1:6789`
- Lidarr API root: `/api/v1`
- Music library root: `/mnt/nas/media/Music`
- Tagging command: `beet-nas` (installed wrapper for beets configured for the NAS music library)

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
9. After Lidarr imports the album into `/mnt/nas/media/Music/<Artist>/<Album (Year)>`, run `beet-nas` on the imported album folder to add/repair tags and embedded artwork.
10. Rescan/refresh Lidarr if beets changed files significantly.

Important:
- Lidarr root folders must be final library paths, not NZBGet completed download paths.
- The expected/only normal Lidarr root folder is `/mnt/nas/media/Music`.
- Do not add `/var/lib/nzbget/downloads/completed/Music` as a Lidarr root folder. Use remote path mappings for download-client completed paths instead.
- If Lidarr reports `Destination folder ... is not in a Root Folder`, fix the artist/root-folder configuration so the artist lives under `/mnt/nas/media/Music`.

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

## Post-import tagging with beet-nas

After Lidarr has imported an album, use `beet-nas` to tag the album files in place. The wrapper is configured declaratively to use:

```yaml
directory: /mnt/nas/media/Music
move: no
copy: no
write: yes
plugins: musicbrainz, chroma, fetchart, embedart, scrub, mbsync
```

Typical supervised tagging run:

```bash
ALBUM_DIR='/mnt/nas/media/Music/Michael Jackson/Dangerous (1991)'
beet-nas import "$ALBUM_DIR"
```

Useful checks:

```bash
beet-nas ls 'artist:Michael Jackson album:Dangerous'
beet-nas info "$ALBUM_DIR"/*.flac | head -80
```

If tags were changed, refresh Lidarr's view of the artist/album:

```bash
curl -fsS -X POST -H "X-Api-Key: $LIDARR_API" -H 'Content-Type: application/json' \
  "$BASE/command" \
  -d '{"name":"RescanFolders","folders":["/mnt/nas/media/Music/Michael Jackson"]}'
```

Notes:
- Prefer a supervised `beet-nas import` for new albums so bad matches are not accepted silently.
- Do not point beets at NZBGet completed folders. Tag only the final imported album folder under `/mnt/nas/media/Music`.
- The command is `beet-nas` in this repo, not `beets-nas`.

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

Do not add the NZBGet completed directory as a root folder. If completed-path imports fail, check Lidarr's download-client remote path mappings instead.

## Verification

```bash
curl -fsS -H "X-Api-Key: $LIDARR_API" "$BASE/queue" | python -m json.tool
curl -fsS -H "X-Api-Key: $LIDARR_API" "$BASE/command" | python -m json.tool
```

If the item is queued in Lidarr but not downloading, check whether NZBGet is paused.

## Notes

- This is usually a live-only app action, not a repo change.
- Be careful to pick the right artist and album.
- If `rootfolder` is empty, add `/mnt/nas/media/Music` before expecting imports to work.
- Lidarr imports can fail even when downloads succeed if the artist destination path is not under `/mnt/nas/media/Music`.
- After import, tag the final album directory with `beet-nas import "$ALBUM_DIR"` and report whether tagging completed or needs user review.
- Report whether the artist was added, the album search was triggered, the release was queued/imported successfully, and tags/artwork were applied with `beet-nas`.
