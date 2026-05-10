# NFC Music Proxy

Tiny aiohttp HTTP server that mediates between an ESP32 (NFC reader) and Music Assistant on dawnstar.

## Why a proxy

See `docs/esp32-denon-music-control-pros-cons.md`. Summary:
- ESP32 stays simple (just HTTP POSTs)
- MA token never leaves dawnstar
- NFC tag → media URI mapping is centralized and editable without reflashing
- HEOS direct fallback keeps play/pause/next working if MA is down

## Endpoints

ESP32 talks to `http://dawnstar:8090` (no auth on this side).

| Method | Path | Body | Purpose |
|---|---|---|---|
| GET | `/health` | — | MA reachability + active player |
| GET | `/players` | — | List MA players |
| POST | `/player` | `{"player_id":"..."}` | Set active player for control routes |
| GET | `/tags` | — | List configured tag bindings |
| POST | `/tag/<tag_id>` | mapping (see below) | Bind/replace tag |
| DELETE | `/tag/<tag_id>` | — | Unbind tag |
| POST | `/scan` | `{"tag_id":"..."}` | Resolve tag → URI → play on its player |
| POST | `/control/{play\|pause\|play_pause\|stop\|next\|previous}` | — | Transport on active player |

Tag mapping shape:

```json
{
  "type": "artist|album|playlist|track",
  "name": "Adele",
  "uri": "library://album/123",
  "player_id": "denon..."
}
```

`name` is searched against MA's library (`music/search`); the first hit's URI is used. If `uri` is set explicitly it wins. `player_id` overrides the proxy's active player for that tag.

## Example flow

```bash
# Bind a tag to an album
curl -X POST http://dawnstar:8090/tag/04-A1-B2-C3-D4 \
  -H 'content-type: application/json' \
  -d '{"type":"album","name":"21","player_id":"-675947955"}'

# ESP32 scans the tag → POST /scan
curl -X POST http://dawnstar:8090/scan \
  -H 'content-type: application/json' \
  -d '{"tag_id":"04-A1-B2-C3-D4"}'

# Skip / pause
curl -X POST http://dawnstar:8090/control/next
curl -X POST http://dawnstar:8090/control/pause
```

## Configuration

Env vars (all optional, defaults shown):

| Var | Default | Notes |
|---|---|---|
| `MA_BASE_URL` | `http://10.27.0.2:8095` | netns-internal URL |
| `MA_TOKEN_FILE` | `/run/secrets/music-assistant-token` | sops-managed long-lived MA token |
| `HEOS_HOST` | `192.168.0.53` | Denon DNP-800NE on the upstream LAN |
| `HEOS_PORT` | `1255` | HEOS control port |
| `TAGS_FILE` | `/var/lib/nfc-music-proxy/tags.json` | persisted tag → media map |
| `LISTEN_HOST` | `0.0.0.0` | |
| `LISTEN_PORT` | `8090` | |
| `DEFAULT_PLAYER_ID` | _(empty)_ | active player if `/player` not called |
| `LOG_LEVEL` | `INFO` | |

## Failure model

- **MA down, HEOS up**: `/scan` returns 503 (can't resolve URI without MA), but `/control/*` falls back to HEOS TCP.
- **MA up, HEOS down**: everything works through MA.
- **Both down**: 503 across the board.

The MA WebSocket connection is persistent and reconnects lazily on the next call.

## Run locally for testing

```bash
# proxy expects aiohttp; nixpkgs#python3Packages.aiohttp suffices
nix shell nixpkgs#python3 nixpkgs#python3Packages.aiohttp -c \
  python3 source-code/nfc-music-proxy/proxy.py
```

Without an `MA_TOKEN_FILE` it'll start in HEOS-only mode (controls work; `/scan` won't resolve).

## Wiring as a NixOS service

Not yet wired. To make it persistent, add a `systemd.services.nfc-music-proxy` unit in `homelab/ai-managed-module.nix` that runs `python3 proxy.py` with the env vars above, request a sops secret for `music-assistant-token`, and (optionally) publish the port via `homelab.aiFirewall.lanTcpPorts = [8090]` if the ESP32 lives on the LAN side.
