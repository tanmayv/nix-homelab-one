---
name: download-movie
description: Add a movie to Radarr on dawnstar and trigger a search/download through Prowlarr and NZBGet.
allowed-tools: read edit write bash
---

# Download movie

Use this skill when asked to queue or download a movie through the homelab media stack.

## Read first

- `AGENTS.md`
- `/home/tanmay/nix-homelab-config/.pi/skills/working-with-arr-apps/SKILL.md`

## Goal

Queue a movie in `Radarr`, let `Prowlarr` provide indexers, and send the release to `NZBGet`.

## Local services

- Radarr: `http://127.0.0.1:7878`
- Prowlarr: `http://127.0.0.1:9696`
- NZBGet: `http://127.0.0.1:6789`
- Radarr API root: `/api/v3`

## Workflow

1. Get or use the Radarr API key.
2. Check `rootfolder` and `qualityprofile`.
3. Look up the movie with `/movie/lookup?term=...`.
4. Pick the correct result.
5. POST to `/movie` with:
   - `rootFolderPath`
   - `path`
   - `qualityProfileId`
   - `monitored = true`
   - `minimumAvailability = "released"`
   - `addOptions.searchForMovie = true`
6. Verify via:
   - `/command`
   - `/queue`
   - NZBGet queue/status if needed

## Example

```bash
set -euo pipefail

RADARR_API='replace-me'
BASE='http://127.0.0.1:7878/api/v3'
TERM='Predestination'
ROOT='/mnt/nas/media/Movies'
QUALITY_PROFILE_ID=4  # HD-1080p (<20GB, no Remux)

lookup=$(mktemp)
curl -fsS -H "X-Api-Key: $RADARR_API" "$BASE/movie/lookup?term=$TERM" > "$lookup"

python - <<'PY' "$lookup" "$RADARR_API" "$BASE" "$ROOT" "$QUALITY_PROFILE_ID"
import sys, json, urllib.request
movie = json.load(open(sys.argv[1]))
if isinstance(movie, list):
    movie = movie[0]
movie['qualityProfileId'] = int(sys.argv[5])
movie['rootFolderPath'] = sys.argv[4]
movie['path'] = f"{sys.argv[4]}/{movie['title']} ({movie['year']})"
movie['monitored'] = True
movie['minimumAvailability'] = 'released'
movie['addOptions'] = {'searchForMovie': True}
req = urllib.request.Request(
    sys.argv[3] + '/movie',
    data=json.dumps(movie).encode(),
    headers={'X-Api-Key': sys.argv[2], 'Content-Type': 'application/json'},
    method='POST',
)
with urllib.request.urlopen(req) as r:
    print(r.read().decode())
PY
```

## Verification

```bash
curl -fsS -H "X-Api-Key: $RADARR_API" "$BASE/queue" | python -m json.tool
curl -fsS -H "X-Api-Key: $RADARR_API" "$BASE/command" | python -m json.tool
```

If the item is queued in Radarr but not downloading, check whether NZBGet is paused.

## Notes

- This is usually a live-only app action, not a repo change.
- Be careful not to queue the wrong movie when multiple lookup matches exist.
- If `rootfolder` is empty, you may still be able to use the known media path directly if it exists and Radarr accepts it.
- Prefer Radarr quality profile `4` (`HD-1080p (<20GB, no Remux)`) for normal movie requests.
- Report whether the movie was added, searched, queued, and eventually imported into `/mnt/nas/media/Movies`.
