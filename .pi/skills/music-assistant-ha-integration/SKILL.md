---
name: music-assistant-ha-integration
description: Diagnose and configure Music Assistant on dawnstar, including HA integration, NAS filesystem playlist import/export, MiniDLNA playlist sync, and Denon playback/browsing behavior.
allowed-tools: read edit write bash
---

# Music Assistant operations

Use this skill when Music Assistant on `dawnstar` needs to be set up, repaired, or diagnosed, including:
- Home Assistant <-> Music Assistant integration
- NAS filesystem playlist import/export
- MiniDLNA/Denon playlist sync
- Music Assistant API/token usage

## Read first

- `AGENTS.md`
- `homelab/ai-managed-module.nix` (MA service definition)
- `homelab/ai-secrets.nix` (HA long-lived token request)

## Playlist workflow: Music Assistant, MiniDLNA, Denon

### Important model

- Music Assistant builtin/editable playlists can live in MA state and under:

```text
/var/lib/private/music-assistant/playlists/*.m3u
```

- The shared playlist format for Music Assistant filesystem import, MiniDLNA indexing, and Denon browsing is root-level M3U files under:

```text
/mnt/nas/media/Music/*.m3u
```

- MiniDLNA remains the DLNA MediaServer for Denon native "Music Server" browsing. Music Assistant's `dlna` provider is player/control-side, not a DLNA MediaServer replacement.
- Music Assistant should use the NAS filesystem provider pointed at `/mnt/nas/media/Music`, not MiniDLNA as a music source.

### Installed commands

These are installed on `dawnstar` via `environment.systemPackages`:

```bash
sync-ma-playlists --help
create-music-playlist --help
```

`sync-ma-playlists` wraps `scripts/sync-ma-minidlna-playlists.py` with defaults:

```bash
--target root
--prune-non-target
--restart-minidlna
--wait-music-assistant
```

It reads Music Assistant API token from:
1. `MUSIC_ASSISTANT_TOKEN`
2. `/run/secrets/music-assistant-token`

It only restarts MiniDLNA and triggers Music Assistant filesystem playlist sync when playlist files changed.

### Create a playlist programmatically

Use root-relative paths under `/mnt/nas/media/Music` or absolute paths inside that tree:

```bash
create-music-playlist "Best of MJ" \
  "Michael Jackson/Dangerous (1991)/01 - Jam.flac" \
  "Michael Jackson/Dangerous (1991)/02 - Why You Wanna Trip on Me.flac"
```

Append to an existing playlist:

```bash
create-music-playlist --append "Best of MJ" \
  "Michael Jackson/Dangerous (1991)/03 - In the Closet.flac"
```

This writes:

```text
/mnt/nas/media/Music/Best of MJ.m3u
```

then runs the sync workflow.

### Sync existing playlists

```bash
sudo sync-ma-playlists
```

If using an environment token:

```bash
read -rs MUSIC_ASSISTANT_TOKEN
sudo --preserve-env=MUSIC_ASSISTANT_TOKEN sync-ma-playlists
unset MUSIC_ASSISTANT_TOKEN
```

If no token is present, the script still normalizes/writes M3U files and restarts MiniDLNA when needed, but Music Assistant API sync is skipped with a warning.

### Music Assistant API/token notes

Create a long-lived token in the Music Assistant UI and store it securely. Do not confuse it with the HA long-lived token. For ad-hoc use, prefer:

```bash
read -rs MUSIC_ASSISTANT_TOKEN
sudo --preserve-env=MUSIC_ASSISTANT_TOKEN sync-ma-playlists
unset MUSIC_ASSISTANT_TOKEN
```

For persistent automation, store it as a SOPS secret at `/run/secrets/music-assistant-token` and run `sync-ma-playlists` without exporting the variable.

### Verify playlist import

Music Assistant API endpoint:

```text
http://10.27.0.2:8095/api
```

Query playlists with an MA token:

```bash
curl -fsS -X POST http://10.27.0.2:8095/api \
  -H "Authorization: Bearer $MUSIC_ASSISTANT_TOKEN" \
  -H 'content-type: application/json' \
  -d '{"command":"music/playlists/library_items","args":{"limit":100}}' | python3 -m json.tool
```

Trigger playlist-only filesystem sync directly:

```bash
curl -fsS -X POST http://10.27.0.2:8095/api \
  -H "Authorization: Bearer $MUSIC_ASSISTANT_TOKEN" \
  -H 'content-type: application/json' \
  -d '{"command":"music/sync","args":{"media_types":["playlist"],"providers":["filesystem_local--LLotuwbh"]}}' | python3 -m json.tool
```

Known filesystem provider instance on dawnstar:

```text
filesystem_local--LLotuwbh
```

### MiniDLNA verification

MiniDLNA endpoint:

```text
http://127.0.0.1:8200
```

Playlist files under `/mnt/nas/media/Music/*.m3u` should appear in Denon under the MiniDLNA server's Music/Playlists view after MiniDLNA restart/rescan. If Denon caches old views, refresh/power-cycle Denon media server browsing.

## Topology you must respect

Both services run inside the `homelab` network namespace, NOT in the host:

| Service | Host:port (in netns) | Reachable from netns peers as |
|---|---|---|
| Home Assistant | `0.0.0.0:8123` | `127.0.0.1:8123` or `10.27.0.2:8123` |
| Music Assistant | `0.0.0.0:8095` (frontend/WS), `0.0.0.0:8097` (streams) | `127.0.0.1:8095` or `10.27.0.2:8095` |

Implications:
- Configure both sides to talk to each other on `127.0.0.1` — same netns, no proxy needed.
- Do NOT use the dawnstar WAN IP (`192.168.0.200`); the host's loopback isn't reachable inside the netns and vice versa.
- For nginx reverse proxy entries (e.g. `music.mundus.in`), the upstream must use the netns LAN IP (`http://10.27.0.2:8095`), not `127.0.0.1` — nginx runs in the host namespace.

## Two distinct tokens

Confusing because both are sometimes called "long-lived token". They are NOT interchangeable.

| Direction | Token type | Source | Where stored |
|---|---|---|---|
| HA -> MA | **MA-issued JWT** (signed with MA's `jwt_secret`, `sub` = MA user_id, `jti` matches a row in `auth_tokens`) | Generated by MA when HA pairs via the integration setup flow | `/var/lib/hass/.storage/core.config_entries`, under the `music_assistant` entry's `data.token` |
| MA -> HA | **HA long-lived access token** (HA's auth manager) | Created in HA UI -> Profile -> Long-lived access tokens; managed in this repo as a sops secret | `/run/secrets/home_assistant_long_lived_token` (sops), and inlined into MA's `settings.json` as the `hass` provider's `token` value |

How to tell them apart by decoding the JWT payload:
- MA token has fields: `sub`, `jti`, `iat`, `exp`, `username`, `role`, `token_name`, `is_long_lived`
- HA token has fields: `iss` (= HA instance id), `iat`, `exp` (and that's it)

Reusing the wrong token causes `Authentication failed: Invalid or expired token` on the receiving side.

## File locations

```
/var/lib/music-assistant/
  settings.json     # all MA config: providers, players, core, server_id
  auth.db           # MA users + MA-issued tokens (users, auth_tokens tables)
  library.db        # tracked tracks/albums/artists

/var/lib/hass/.storage/
  core.config_entries  # HA integrations incl. music_assistant entry (URL + token)
```

Both DBs lock while the service runs. To inspect, copy first:

```bash
sudo cp /var/lib/music-assistant/auth.db /tmp/ma_auth_copy.db
sudo nix shell nixpkgs#sqlite -c sqlite3 /tmp/ma_auth_copy.db ".dump"
```

## Setup workflow (clean)

1. Confirm both services are running and reachable inside the netns:

```bash
sudo ip netns exec homelab ss -tlnp | grep -E ':8095|:8123'
sudo ip netns exec homelab curl -fsS http://127.0.0.1:8095/info | python3 -m json.tool
sudo ip netns exec homelab curl -sS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8123/api/    # expect 401 without token
```

2. Make sure HA's long-lived token sops secret is active (this is consumed by MA's `hass` provider):

```bash
ls -la /run/secrets/home_assistant_long_lived_token
```

If missing, fix the AI-secrets activation first — see the homelab-add-secret skill.

3. **MA -> HA** (so MA can see HA entities/media players). Edit `/var/lib/music-assistant/settings.json` while MA is stopped:

```python
providers["hass"] = {
  "type": "metadata",
  "domain": "hass",
  "instance_id": "hass",
  "enabled": True,
  "values": {
    "url": "http://127.0.0.1:8123",
    "token": "<contents of /run/secrets/home_assistant_long_lived_token>",
    "verify_ssl": False,
  },
}
```

4. **HA -> MA** (so HA can control MA players). The proper path is the HA UI's "Add integration -> Music Assistant" flow, which triggers a pairing handshake and gets MA to issue a fresh token. If you have to do it offline (without UI), edit `/var/lib/hass/.storage/core.config_entries` while HA is stopped:

```python
entry = next(e for e in d['data']['entries'] if e['domain'] == 'music_assistant')
entry['data']['url']   = 'http://127.0.0.1:8095'
entry['data']['token'] = '<MA-issued JWT>'   # NOT the HA long-lived token
```

The MA-issued token must:
- Be signed with the value of `jwt_secret` from MA's `auth.db` `settings` table
- Have `sub` matching a row in `auth.db` `users.user_id`
- Have `jti` matching a row in `auth.db` `auth_tokens.token_id`
- Not be expired (`exp` in the future)

5. Start MA first, wait for it to be ready, then start HA:

```bash
sudo systemctl start music-assistant
until sudo ip netns exec homelab curl -fsS http://127.0.0.1:8095/info 2>/dev/null | grep -q '"status": "running"'; do sleep 2; done
sudo systemctl start home-assistant
```

The order matters because each side retries on connect failure but verbose errors clutter logs if started in the wrong order.

## Verification

After both services are up:

```bash
TOKEN=$(sudo cat /run/secrets/home_assistant_long_lived_token)

# HA's view of the MA integration: should be state=loaded, reason=null
sudo ip netns exec homelab curl -fsS -H "Authorization: Bearer $TOKEN" \
  http://127.0.0.1:8123/api/config/config_entries/entry | \
  python3 -c "
import json,sys
for e in json.load(sys.stdin):
    if e.get('domain')=='music_assistant':
        print(json.dumps({k:e.get(k) for k in ['title','state','reason']}, indent=2))"

# MA's view of the hass provider: last_error should be 'none'
sudo cat /var/lib/music-assistant/settings.json | python3 -c "
import json,sys
s = json.load(sys.stdin)
for _, p in s.get('providers',{}).items():
    if p.get('domain') == 'hass':
        print(f\"hass enabled={p['enabled']} last_error={p.get('last_error') or 'none'}\")"

# MA should expose its players in HA as media_player.*
sudo ip netns exec homelab curl -fsS -H "Authorization: Bearer $TOKEN" \
  http://127.0.0.1:8123/api/states | python3 -c "
import json,sys
print([e['entity_id'] for e in json.load(sys.stdin) if e['entity_id'].startswith('media_player.')])"
```

Expected:
- HA integration entry: `state: loaded`, `reason: null`
- MA `hass` provider: `enabled=True`, `last_error=none`
- A few `media_player.*` entities exposed (one per MA-controlled player)

## Common failure modes

| Symptom | Diagnosis | Fix |
|---|---|---|
| `state: setup_error`, `reason: "Authentication failed: Invalid or expired token"` on HA side | The token in `core.config_entries` is the HA long-lived token, not an MA-issued JWT | Repair: re-pair via UI, or write the correct MA-issued token directly |
| `last_error: Cannot connect to host 127.0.0.1:8123 ...` on MA `hass` provider | Either HA is not started yet, or the URL is wrong, or MA was started before HA was ready | Restart MA after HA is up, or set `url` to `http://127.0.0.1:8123` |
| 502 on `https://music.mundus.in` | nginx `upstream` set to `127.0.0.1:8095`, but MA is in netns; host loopback can't reach it | In `homelab/ai-managed-module.nix`, set the `upstream` to `http://10.27.0.2:8095` (the netns LAN IP) |
| Music Assistant frontend prompts for server URL/IP repeatedly | Frontend WebSocket can't reach MA — either proxy 502s, mixed content (HTTPS page trying HTTP WS), or stale localStorage from a previous URL | Fix the proxy upstream first, then clear browser site data for the origin |
| MA `last_error` shows the OLD error after a successful restart | `settings.json` is updated lazily; trust the journalctl logs (`Loaded plugin provider Home Assistant`) over the persisted `last_error` field | Rely on `journalctl -u music-assistant` lines for live state |

## Persistence note

Both `core.config_entries` (HA) and `settings.json` (MA) are runtime state files, not declarative Nix config. The `homelab.backups.items.music-assistant` and HA's own state cover them, so a restore brings them back. But these files are not regenerated from the flake on rebuild — if they get wiped, the integration must be redone via UI pairing or by re-applying this skill.

The declarative parts (which DO live in `homelab/ai-managed-module.nix`) are:
- `services.music-assistant.providers` (which provider Python deps to install)
- `services.home-assistant.extraComponents` (must include `"music_assistant"`)
- The reverse-proxy `homelab.services.services."music.mundus.in"` upstream

## Validation

For repo changes:

```bash
./scripts/check-ai-boundaries.sh
nix flake check
```

For the live integration state, use the verification block above.

## Summary checklist

When done, report:
- which side(s) of the integration were changed (HA -> MA, MA -> HA, or both)
- whether the change was live-only (storage/JSON edits) or declarative (`ai-managed-module.nix`)
- whether a sops secret was added or used
- the verification result (HA integration state, MA `hass` last_error, exposed media_player entities)
