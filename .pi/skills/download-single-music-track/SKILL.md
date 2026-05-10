---
name: download-single-music-track
description: Download one-off music tracks through slskd on dawnstar, then verify automatic beets tagging/import into the NAS music library.
allowed-tools: read edit write bash
---

# Download single music track

Use this skill when asked to download a single song/track without queueing a full album in Lidarr.

## Goal

Use `slskd` (Soulseek) to find and download one audio file, then verify `slskd-import` and `beet-nas` move/tag it into:

`/mnt/nas/media/Music/<Artist>/<Album>/<track> - <title>`

If beets cannot identify it, the importer should move it to:

`/mnt/nas/media/Music/Unknown/Unknown/<original filename>`

## Local services and paths

- slskd UI/API: `http://127.0.0.1:5030`
- slskd API root: `http://127.0.0.1:5030/api/v0`
- slskd env/credentials: `/run/secrets/slskd-env`
- slskd download dir: `/var/lib/slskd/downloads`
- slskd importer service: `slskd-import.service`
- slskd importer triggers: `slskd-import.path`, `slskd-import.timer`
- Music library root: `/mnt/nas/media/Music`
- Beets wrapper: `beet-nas`

## Important behavior

- `slskd-import` is optimized for one-off tracks.
- It imports as singleton tracks with beets so the full album does not need to be downloaded.
- Beets writes tags and moves files.
- The importer also runs canonicalization logic to prefer a regular artist album over compilation albums when MusicBrainz data allows it.
- If still unidentified, audio files are moved to `Unknown/Unknown`.

## Safe workflow

1. Check slskd is running:

```bash
systemctl is-active slskd
```

2. Authenticate to slskd using `/run/secrets/slskd-env`; never print secret values.

3. Search slskd for the track. Prefer queries including song title and artist, but if strict queries return no results, retry with just the title.

4. Choose a result that:
   - is audio: `.flac`, `.mp3`, `.m4a`, `.ogg`, `.opus`, `.wav`, `.aac`, `.wma`
   - contains the requested title and artist when possible
   - avoids karaoke, covers, remix, instrumental, videos, and obvious bad matches
   - has low queue length and decent upload speed

5. POST selected file metadata to:

`/api/v0/transfers/downloads/<username>`

6. Poll `/api/v0/transfers/downloads` until the file state is `Completed, Succeeded`.

7. Wait for the importer. It only imports settled files older than about 60 seconds and is triggered by both path and timer units.

8. Verify final location:

```bash
find /mnt/nas/media/Music -type f -iname '*<title words>*' -print
```

9. Check importer logs:

```bash
journalctl -u slskd-import -b --no-pager -n 120
```

10. Verify tags were written:

```bash
nix shell nixpkgs#ffmpeg -c ffprobe -v error \
  -show_entries format_tags=album,album_artist,artist,title,track,date \
  -of json '<final-file>'
```

## Python API helper pattern

Use this pattern for ad-hoc downloads. Do not log credentials.

```python
import json, re, time, uuid, urllib.parse, urllib.request
from pathlib import Path

BASE = 'http://127.0.0.1:5030/api/v0'

def load_env(path='/run/secrets/slskd-env'):
    env = {}
    for line in Path(path).read_text().splitlines():
        line = line.strip()
        if line and not line.startswith('#') and '=' in line:
            k, v = line.split('=', 1)
            env[k.strip()] = v.strip().strip('"').strip("'")
    return env

def req(method, path, token=None, data=None):
    body = json.dumps(data).encode() if data is not None else None
    headers = {'Content-Type': 'application/json'}
    if token:
        headers['Authorization'] = 'Bearer ' + token
    request = urllib.request.Request(BASE + path, data=body, headers=headers, method=method)
    with urllib.request.urlopen(request, timeout=30) as response:
        raw = response.read()
        return json.loads(raw.decode()) if raw else None

env = load_env()
token = req('POST', '/session', data={
    'username': env['SLSKD_USERNAME'],
    'password': env['SLSKD_PASSWORD'],
})['token']

search_id = str(uuid.uuid4())
query = 'Track Title Artist Name'
req('POST', '/searches', token, {'id': search_id, 'searchText': query})

# Poll /searches/{id}/responses, rank candidate files, then:
# req('POST', f'/transfers/downloads/{urllib.parse.quote(username, safe="")}', token, [file_obj])
```

## Troubleshooting

- If search returns no results, retry with fewer terms or just the song title.
- If download completes but remains in `/var/lib/slskd/downloads`, wait for the timer or run:

```bash
sudo systemctl start slskd-import.service
```

- If beets chooses a compilation album incorrectly, inspect:

```bash
sudo -u tanmay HOME=/home/tanmay beet-nas ls -f '$path | $artist | $albumartist | $album | $track | $title | $mb_albumid | $mb_trackid' '<query>'
```

- For a manual correction, use `beet-nas modify -w -m ...` so tags are written and the file is moved.
