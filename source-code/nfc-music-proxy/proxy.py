#!/usr/bin/env python3
"""NFC Music Proxy.

Tiny HTTP server that sits between an ESP32 (NFC reader) and Music Assistant
on dawnstar. ESP32 sends simple HTTP requests; the proxy maps NFC tag IDs
to Music Assistant library URIs (artist/album/playlist/track), forwards
playback commands over MA's WebSocket API, and falls back to the Denon's
HEOS TCP API for basic play/pause/next/prev when MA is unreachable.

No auth on the ESP32-facing side (per current design); proxy holds the MA
token and HEOS endpoint locally.

Endpoints:
  GET  /health
  GET  /players                       - list MA players
  POST /player                        - {"player_id": "..."} set active
  GET  /tags                          - list configured tag mappings
  POST /tag/<tag_id>                  - bind tag to media item
  DELETE /tag/<tag_id>                - unbind tag
  POST /scan                          - {"tag_id": "..."} scan + play
  POST /control/{play|pause|play_pause|stop|next|previous}
"""

from __future__ import annotations

import asyncio
import json
import logging
import os
from collections import deque
from pathlib import Path
from typing import Any

from aiohttp import ClientSession, ClientWebSocketResponse, WSMsgType, web

LOG = logging.getLogger("nfc-music-proxy")

# --- config (env-overridable) -------------------------------------------------

MA_BASE_URL = os.environ.get("MA_BASE_URL", "http://10.27.0.2:8095")
MA_WS_URL = (
    MA_BASE_URL.replace("https://", "wss://").replace("http://", "ws://") + "/ws"
)
MA_TOKEN_FILE = os.environ.get("MA_TOKEN_FILE", "/run/secrets/music-assistant-token")
HEOS_HOST = os.environ.get("HEOS_HOST", "192.168.0.53")
HEOS_PORT = int(os.environ.get("HEOS_PORT", "1255"))
TAGS_FILE = Path(os.environ.get("TAGS_FILE", "/var/lib/nfc-music-proxy/tags.json"))
LISTEN_HOST = os.environ.get("LISTEN_HOST", "0.0.0.0")
LISTEN_PORT = int(os.environ.get("LISTEN_PORT", "8090"))
DEFAULT_PLAYER_ID = os.environ.get("DEFAULT_PLAYER_ID", "")
MA_CALL_TIMEOUT = float(os.environ.get("MA_CALL_TIMEOUT", "10"))
PROXY_TOKEN_FILE = os.environ.get(
    "PROXY_TOKEN_FILE", "/run/secrets/nfc-music-proxy-token"
)
SCAN_DEBOUNCE_SECONDS = float(os.environ.get("SCAN_DEBOUNCE_SECONDS", "5"))


# --- Music Assistant WebSocket client -----------------------------------------


class MAClient:
    """Persistent WebSocket client. Reconnects lazily on failure."""

    def __init__(self, ws_url: str, token: str | None) -> None:
        self.ws_url = ws_url
        self.token = token
        self._ws: ClientWebSocketResponse | None = None
        self._session: ClientSession | None = None
        self._next_id = 1
        self._pending: dict[str, asyncio.Future[Any]] = {}
        self._reader_task: asyncio.Task[None] | None = None
        self._lock = asyncio.Lock()

    async def _connect(self) -> None:
        if self._ws and not self._ws.closed:
            return
        self._session = ClientSession()
        self._ws = await self._session.ws_connect(self.ws_url, heartbeat=30)
        # MA pushes a server_info message on connect.
        first = await self._ws.receive_json()
        LOG.info("MA connected: server_id=%s", first.get("server_id"))
        self._reader_task = asyncio.create_task(self._reader())
        if self.token:
            await self._send_recv("auth", {"token": self.token})
            LOG.info("MA authenticated")

    async def _cleanup(self) -> None:
        for fut in self._pending.values():
            if not fut.done():
                fut.cancel()
        self._pending.clear()
        if self._reader_task and not self._reader_task.done():
            self._reader_task.cancel()
        if self._ws and not self._ws.closed:
            await self._ws.close()
        if self._session and not self._session.closed:
            await self._session.close()
        self._ws = None
        self._session = None
        self._reader_task = None

    async def _reader(self) -> None:
        try:
            assert self._ws is not None
            async for msg in self._ws:
                if msg.type is not WSMsgType.TEXT:
                    continue
                try:
                    data = msg.json()
                except Exception:
                    continue
                mid = data.get("message_id")
                if mid is None:
                    # event push, not a command response — ignore
                    continue
                fut = self._pending.pop(mid, None)
                if not fut or fut.done():
                    continue
                if "error_code" in data:
                    fut.set_exception(
                        RuntimeError(
                            data.get("details") or f"MA error {data.get('error_code')}"
                        )
                    )
                else:
                    fut.set_result(data.get("result"))
        except asyncio.CancelledError:
            pass
        except Exception:
            LOG.exception("MA reader died; will reconnect on next call")

    async def _send_recv(
        self, command: str, args: dict[str, Any] | None = None,
        timeout: float = MA_CALL_TIMEOUT,
    ) -> Any:
        assert self._ws is not None
        # MA's CommandMessage requires message_id as a string.
        mid = str(self._next_id)
        self._next_id += 1
        loop = asyncio.get_event_loop()
        fut: asyncio.Future[Any] = loop.create_future()
        self._pending[mid] = fut
        await self._ws.send_json(
            {"command": command, "message_id": mid, "args": args or {}}
        )
        try:
            return await asyncio.wait_for(fut, timeout=timeout)
        except asyncio.TimeoutError:
            raise RuntimeError(f"MA call {command!r} timed out after {timeout}s")
        finally:
            self._pending.pop(mid, None)

    async def call(
        self,
        command: str,
        args: dict[str, Any] | None = None,
        timeout: float = MA_CALL_TIMEOUT,
        attempts: int = 2,
    ) -> Any:
        async with self._lock:
            attempts = max(1, attempts)
            for attempt in range(attempts):
                try:
                    await self._connect()
                    return await self._send_recv(command, args, timeout=timeout)
                except Exception as e:
                    LOG.warning(
                        "MA call %s attempt %d/%d failed: %s",
                        command,
                        attempt + 1,
                        attempts,
                        e,
                    )
                    await self._cleanup()
                    if attempt == attempts - 1:
                        raise


# --- Denon HEOS direct fallback -----------------------------------------------


class HEOSClient:
    """Minimal HEOS TCP client for basic transport controls.

    Each command opens a fresh TCP connection — HEOS' control port supports
    that and avoids long-lived state.
    """

    def __init__(self, host: str, port: int) -> None:
        self.host = host
        self.port = port

    async def _send(self, cmd: str, timeout: float = 5.0) -> dict[str, Any]:
        reader, writer = await asyncio.open_connection(self.host, self.port)
        try:
            LOG.debug("HEOS command: %s", cmd)
            writer.write((cmd + "\r\n").encode())
            await writer.drain()
            buf = b""
            last: dict[str, Any] | None = None
            # HEOS frames each response with a trailing \r\n. Some browse
            # commands first return "command under process" and then the real
            # response on the same connection, so keep reading until a final
            # response arrives or the timeout expires.
            deadline = asyncio.get_event_loop().time() + timeout
            while True:
                remaining = deadline - asyncio.get_event_loop().time()
                if remaining <= 0:
                    break
                try:
                    chunk = await asyncio.wait_for(reader.read(4096), timeout=remaining)
                except asyncio.TimeoutError:
                    break
                if not chunk:
                    break
                buf += chunk
                while b"\r\n" in buf:
                    line, buf = buf.split(b"\r\n", 1)
                    if not line:
                        continue
                    try:
                        last = json.loads(line.decode("utf-8", "replace"))
                    except Exception:
                        last = {"raw": line.decode("utf-8", "replace")}
                    message = ((last.get("heos") or {}).get("message") or "")
                    if "command under process" not in message:
                        return last
            if last is not None:
                return last
            raise RuntimeError(f"no HEOS response for {cmd}")
        finally:
            writer.close()
            try:
                await writer.wait_closed()
            except Exception:
                pass

    async def players(self) -> list[dict[str, Any]]:
        resp = await self._send("heos://player/get_players")
        return list(resp.get("payload") or [])

    async def first_player_id(self) -> int:
        for p in await self.players():
            return int(p["pid"])
        raise RuntimeError("no HEOS players returned")

    async def default_player_id(self) -> str:
        players = await self.players()
        for p in players:
            name = str(p.get("name") or "")
            model = str(p.get("model") or "")
            if "denon" in name.lower() or "denon" in model.lower():
                return str(p["pid"])
        if players:
            return str(players[0]["pid"])
        raise RuntimeError("no HEOS players returned")

    async def control(self, action: str) -> dict[str, Any]:
        pid = await self.first_player_id()
        if action in ("play", "pause", "stop"):
            return await self._send(
                f"heos://player/set_play_state?pid={pid}&state={action}"
            )
        if action == "next":
            return await self._send(f"heos://player/play_next?pid={pid}")
        if action == "previous":
            return await self._send(f"heos://player/play_previous?pid={pid}")
        if action == "play_pause":
            now = await self._send(f"heos://player/get_play_state?pid={pid}")
            state = (now.get("heos") or {}).get("message", "")
            new = "pause" if "state=play" in state else "play"
            return await self._send(
                f"heos://player/set_play_state?pid={pid}&state={new}"
            )
        raise ValueError(f"unsupported HEOS action: {action}")


# --- tag store ----------------------------------------------------------------


class TagStore:
    """Tiny JSON-file backed map: tag_id -> mapping dict."""

    def __init__(self, path: Path) -> None:
        self.path = path
        path.parent.mkdir(parents=True, exist_ok=True)
        if not path.exists():
            path.write_text("{}")
        self._cache: dict[str, dict[str, Any]] = json.loads(path.read_text() or "{}")
        self._lock = asyncio.Lock()

    def all(self) -> dict[str, dict[str, Any]]:
        return dict(self._cache)

    def get(self, tag_id: str) -> dict[str, Any] | None:
        return self._cache.get(tag_id)

    async def set(self, tag_id: str, mapping: dict[str, Any]) -> None:
        async with self._lock:
            self._cache[tag_id] = mapping
            self.path.write_text(json.dumps(self._cache, indent=2, sort_keys=True))

    async def delete(self, tag_id: str) -> bool:
        async with self._lock:
            existed = tag_id in self._cache
            self._cache.pop(tag_id, None)
            self.path.write_text(json.dumps(self._cache, indent=2, sort_keys=True))
            return existed


# --- HTTP routes --------------------------------------------------------------

routes = web.RouteTableDef()


def _record_scan(req: web.Request, event: dict[str, Any]) -> None:
    """Keep a small in-memory scan log for the UI and write structured logs."""
    req.app["recent_scans"].appendleft(event)
    LOG.info("scan event: %s", json.dumps(event, sort_keys=True))


# --- proxy auth middleware ---------------------------------------------------

# Paths exempt from X-Proxy-Token check. The web UI page itself is public so
# the user can land on it; UI JS must still send the header for any API call.
_AUTH_EXEMPT_PATHS = {"/", "/ui", "/ui/"}


@web.middleware
async def proxy_auth_middleware(request: web.Request, handler):
    if request.method == "OPTIONS":
        return await handler(request)
    if request.path in _AUTH_EXEMPT_PATHS:
        return await handler(request)
    expected = request.app.get("proxy_token")
    if not expected:
        return await handler(request)
    presented = request.headers.get("X-Proxy-Token") or request.query.get("token")
    if presented != expected:
        return web.json_response({"error": "X-Proxy-Token required"}, status=401)
    return await handler(request)


@routes.get("/health")
async def health(req: web.Request) -> web.Response:
    ma_ok = False
    server_id = None
    try:
        info = await req.app["ma"].call("info")
        ma_ok = True
        server_id = (info or {}).get("server_id")
    except Exception as e:
        LOG.debug("health: MA unreachable: %s", e)
    return web.json_response(
        {
            "ma_ok": ma_ok,
            "ma_server_id": server_id,
            "active_player": req.app["active_player"],
            "tags": len(req.app["tags"].all()),
        }
    )


async def _ensure_active_player(req: web.Request) -> str:
    active = req.app["active_player"]
    if active:
        return active
    # Prefer the Denon HEOS player. If it is not present, use the first HEOS
    # player returned. Persist it in app state so later scans/UI health see it.
    active = await req.app["heos"].default_player_id()
    req.app["active_player"] = active
    LOG.info("default active player selected: %s", active)
    return active


@routes.get("/players")
async def list_players(req: web.Request) -> web.Response:
    try:
        players = await req.app["ma"].call("players/all")
    except Exception as e:
        return web.json_response({"error": f"ma: {e}"}, status=503)
    out = []
    for p in players or []:
        if p.get("type") != "player":
            continue
        out.append(
            {
                "id": p.get("player_id"),
                "name": p.get("display_name") or p.get("name"),
                "available": p.get("available"),
                "powered": p.get("powered"),
                "state": p.get("state"),
            }
        )
    return web.json_response(out)


@routes.post("/player")
async def select_player(req: web.Request) -> web.Response:
    try:
        body = await req.json()
    except Exception:
        return web.json_response({"error": "json body required"}, status=400)
    pid = body.get("player_id") or body.get("id")
    if not pid:
        return web.json_response({"error": "player_id required"}, status=400)
    req.app["active_player"] = pid
    return web.json_response({"active_player": pid})


@routes.get("/tags")
async def list_tags(req: web.Request) -> web.Response:
    return web.json_response(req.app["tags"].all())


@routes.post("/tag/{tag_id}")
async def bind_tag(req: web.Request) -> web.Response:
    tag_id = req.match_info["tag_id"]
    try:
        body = await req.json()
    except Exception:
        return web.json_response({"error": "json body required"}, status=400)
    if "type" not in body:
        return web.json_response({"error": "field 'type' required"}, status=400)
    if "name" not in body and "uri" not in body:
        return web.json_response(
            {"error": "either 'name' or 'uri' required"}, status=400
        )
    allowed = {"artist", "album", "playlist", "track"}
    if body["type"] not in allowed:
        return web.json_response(
            {"error": f"type must be one of {sorted(allowed)}"}, status=400
        )
    await req.app["tags"].set(tag_id, body)
    LOG.info("bound tag %s to %s", tag_id, json.dumps(body, sort_keys=True))
    return web.json_response({"tag_id": tag_id, "mapping": body})


@routes.delete("/tag/{tag_id}")
async def unbind_tag(req: web.Request) -> web.Response:
    tag_id = req.match_info["tag_id"]
    existed = await req.app["tags"].delete(tag_id)
    LOG.info("deleted tag %s existed=%s", tag_id, existed)
    return web.json_response({"deleted": existed})


async def _resolve_uri(
    ma: MAClient, mapping: dict[str, Any]
) -> tuple[str, dict[str, Any]]:
    """Resolve a tag mapping to a Music Assistant URI.

    Returns (uri, matched_item_summary).
    """
    if "uri" in mapping and mapping["uri"]:
        return mapping["uri"], {"uri": mapping["uri"]}

    media_type = mapping["type"]
    name = mapping["name"]
    results = await ma.call(
        "music/search",
        {"search_query": name, "media_types": [media_type], "limit": 5},
    )
    # MA returns either {"<type>s": [...]} or a flat list depending on version.
    # Try common shapes.
    bucket: list[Any] = []
    if isinstance(results, dict):
        bucket = (
            results.get(media_type + "s")
            or results.get(media_type)
            or results.get("items")
            or []
        )
    elif isinstance(results, list):
        bucket = results
    if not bucket:
        raise RuntimeError(f"no {media_type} matching {name!r}")
    item = bucket[0]
    uri = item.get("uri")
    if not uri:
        # Fall back to library URI by item_id + media_type if uri not exposed.
        item_id = item.get("item_id") or item.get("id")
        if item_id is None:
            raise RuntimeError(f"search returned an item without uri: {item!r}")
        uri = f"library://{media_type}/{item_id}"
    summary = {
        "uri": uri,
        "name": item.get("name"),
        "artists": [a.get("name") for a in (item.get("artists") or []) if a],
    }
    return uri, summary


@routes.get("/scans")
async def recent_scans(req: web.Request) -> web.Response:
    return web.json_response(list(req.app["recent_scans"]))


@routes.post("/scan")
async def scan(req: web.Request) -> web.Response:
    try:
        body = await req.json()
    except Exception:
        return web.json_response({"error": "json body required"}, status=400)
    tag_id = body.get("tag_id")
    if not tag_id:
        return web.json_response({"error": "tag_id required"}, status=400)

    now = asyncio.get_event_loop().time()
    recent = req.app["recent_tag_scans"]
    last_scan = recent.get(tag_id)
    if last_scan is not None and now - last_scan < SCAN_DEBOUNCE_SECONDS:
        retry_after = max(0.0, SCAN_DEBOUNCE_SECONDS - (now - last_scan))
        _record_scan(
            req,
            {
                "tag_id": tag_id,
                "status": "ignored_duplicate",
                "retry_after_seconds": round(retry_after, 2),
                "remote": req.remote,
            },
        )
        return web.json_response(
            {
                "ignored": True,
                "reason": "duplicate_scan",
                "message": f"Ignoring duplicate scan for {tag_id}; try again in {retry_after:.1f}s.",
                "tag_id": tag_id,
                "retry_after_seconds": retry_after,
            },
            status=202,
        )
    recent[tag_id] = now

    mapping = req.app["tags"].get(tag_id)
    if not mapping:
        _record_scan(
            req,
            {
                "tag_id": tag_id,
                "status": "unmapped",
                "remote": req.remote,
            },
        )
        return web.json_response(
            {
                "error": f"tag {tag_id} is not bound",
                "tag_id": tag_id,
                "status": "unmapped",
                "map_url": f"/?tag_id={tag_id}&type=playlist",
            },
            status=404,
        )

    player_id = mapping.get("player_id")
    if not player_id:
        try:
            player_id = await _ensure_active_player(req)
        except Exception as e:
            return web.json_response(
                {"error": f"no active player and default selection failed: {e}"},
                status=400,
            )

    try:
        uri, matched = await _resolve_uri(req.app["ma"], mapping)
    except Exception as e:
        _record_scan(
            req,
            {
                "tag_id": tag_id,
                "status": "resolve_failed",
                "error": str(e),
                "mapping": mapping,
                "remote": req.remote,
            },
        )
        return web.json_response({"error": f"resolve failed: {e}"}, status=503)

    try:
        await req.app["ma"].call(
            "player_queues/play_media",
            {"queue_id": player_id, "media": uri},
            # Keep the scan request bounded for the ESP32. Do not issue a
            # separate Denon-direct command on timeout: MA may still complete the
            # request after our local timeout, and a second path can cause
            # duplicate/confusing playback behavior.
            timeout=3.0,
            attempts=1,
        )
    except Exception as e:
        _record_scan(
            req,
            {
                "tag_id": tag_id,
                "status": "play_failed",
                "error": str(e),
                "mapping": mapping,
                "player_id": player_id,
                "uri": uri,
                "remote": req.remote,
            },
        )
        return web.json_response({"error": f"play_media failed: {e}"}, status=503)

    _record_scan(
        req,
        {
            "tag_id": tag_id,
            "status": "played",
            "mapping": mapping,
            "player_id": player_id,
            "uri": uri,
            "matched": matched,
            "remote": req.remote,
        },
    )
    return web.json_response(
        {"played": uri, "player_id": player_id, "matched": matched, "via": "music_assistant"}
    )


_CONTROL_MAP = {
    "play": "players/cmd/play",
    "pause": "players/cmd/pause",
    "play_pause": "players/cmd/play_pause",
    "stop": "players/cmd/stop",
    "next": "players/cmd/next",
    "previous": "players/cmd/previous",
}


async def _control(req: web.Request, action: str) -> web.Response:
    player_id = req.app["active_player"]
    if not player_id:
        return web.json_response({"error": "no active player"}, status=400)
    try:
        await req.app["ma"].call(_CONTROL_MAP[action], {"player_id": player_id})
        return web.json_response(
            {"action": action, "via": "ma", "player_id": player_id}
        )
    except Exception as ma_err:
        LOG.warning("MA control %s failed: %s; trying HEOS fallback", action, ma_err)
        try:
            await req.app["heos"].control(action)
            return web.json_response({"action": action, "via": "heos"})
        except Exception as heos_err:
            return web.json_response(
                {"error": f"ma={ma_err}; heos={heos_err}"}, status=503
            )


_HTML = r"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>NFC Music Proxy</title>
<style>
  :root { color-scheme: dark; font-family: system-ui, sans-serif; }
  body { margin: 0; padding: 1.5rem; background: #0f172a; color: #e2e8f0; max-width: 900px; margin: 0 auto; }
  h1 { margin-top: 0; }
  h2 { margin-top: 2rem; border-bottom: 1px solid #334155; padding-bottom: .35rem; }
  table { width: 100%; border-collapse: collapse; margin-bottom: 1rem; }
  th, td { padding: .5rem .6rem; border-bottom: 1px solid #1e293b; text-align: left; vertical-align: top; }
  th { color: #94a3b8; font-weight: 600; font-size: .85rem; text-transform: uppercase; }
  input, select, button { background: #1e293b; color: #e2e8f0; border: 1px solid #334155; border-radius: 6px; padding: .45rem .6rem; font: inherit; }
  button { cursor: pointer; }
  button.primary { background: #2563eb; border-color: #2563eb; }
  button.danger { background: #b91c1c; border-color: #b91c1c; padding: .25rem .5rem; }
  .row { display: flex; flex-wrap: wrap; gap: .5rem; align-items: center; margin-bottom: 1rem; }
  .row > * { flex: 0 0 auto; }
  .row .grow { flex: 1 1 auto; }
  .pill { display: inline-block; padding: .1rem .5rem; border-radius: 999px; font-size: .8rem; }
  .pill.album { background: #1e3a8a; }
  .pill.artist { background: #7c2d12; }
  .pill.playlist { background: #065f46; }
  .pill.track { background: #4c1d95; }
  .muted { color: #94a3b8; font-size: .9rem; }
  #status { padding: .5rem .75rem; border-radius: 6px; margin-bottom: 1rem; }
  #status.ok { background: #064e3b; color: #a7f3d0; }
  #status.err { background: #7f1d1d; color: #fecaca; }
  code { background: #1e293b; padding: 2px 5px; border-radius: 4px; font-size: .85em; }
  details { background: #1e293b; padding: .5rem .75rem; border-radius: 6px; margin-top: 1rem; }
  summary { cursor: pointer; }
</style>
</head>
<body>
<h1>NFC Music Proxy</h1>
<div id="status" class="muted">Loading…</div>

<h2>Active player</h2>
<div class="row">
  <select id="player-select" class="grow"></select>
  <button id="set-player" class="primary">Set as active</button>
  <button id="refresh-players">Refresh</button>
</div>
<div id="active-player" class="muted"></div>

<h2>Recent scans</h2>
<p class="muted">Unmapped tags scanned by the ESP32 show up here. Use “Map playlist” to prefill the binding form.</p>
<table id="scans-table">
  <thead><tr><th>Tag ID</th><th>Status</th><th>Details</th><th></th></tr></thead>
  <tbody></tbody>
</table>

<h2>NFC tag bindings</h2>
<table id="tags-table">
  <thead><tr><th>Tag ID</th><th>Type</th><th>Name / URI</th><th>Player override</th><th></th></tr></thead>
  <tbody></tbody>
</table>

<h2>Add / replace binding</h2>
<form id="bind-form" class="row">
  <input id="b-tag" placeholder="Tag ID (e.g. 04-A1-B2-C3-D4)" required style="min-width:14rem">
  <select id="b-type">
    <option value="album">Album</option>
    <option value="artist">Artist</option>
    <option value="playlist">Playlist</option>
    <option value="track">Track</option>
  </select>
  <input id="b-name" placeholder="Name to search in MA" class="grow">
  <input id="b-uri" placeholder="…or explicit MA URI" class="grow">
  <select id="b-player"><option value="">(use active player)</option></select>
  <button class="primary" type="submit">Save</button>
</form>

<h2>Test scan</h2>
<form id="scan-form" class="row">
  <input id="s-tag" placeholder="Tag ID to scan" class="grow">
  <button class="primary" type="submit">Scan</button>
</form>

<h2>Transport</h2>
<div class="row">
  <button data-action="play">Play</button>
  <button data-action="pause">Pause</button>
  <button data-action="play_pause">Play/Pause</button>
  <button data-action="next">Next</button>
  <button data-action="previous">Previous</button>
  <button data-action="stop">Stop</button>
</div>

<details>
  <summary>Settings</summary>
  <p class="muted">The proxy token is stored in your browser's localStorage. Clear it to switch.</p>
  <div class="row">
    <input id="token-input" placeholder="X-Proxy-Token" class="grow" style="min-width:20rem">
    <button id="token-set">Set</button>
    <button id="token-clear">Clear</button>
  </div>
</details>

<script>
const TOKEN_KEY = "nfcMusicProxyToken";
function getToken() { return localStorage.getItem(TOKEN_KEY) || ""; }
function setToken(t) { if (t) localStorage.setItem(TOKEN_KEY, t); else localStorage.removeItem(TOKEN_KEY); }

async function api(path, options = {}) {
  const headers = Object.assign({}, options.headers || {});
  const t = getToken();
  if (t) headers["X-Proxy-Token"] = t;
  if (options.body && typeof options.body !== "string") {
    headers["Content-Type"] = "application/json";
    options.body = JSON.stringify(options.body);
  }
  const res = await fetch(path, Object.assign({}, options, { headers }));
  let data = null;
  try { data = await res.json(); } catch {}
  if (!res.ok) {
    const msg = (data && (data.error || JSON.stringify(data))) || ("HTTP " + res.status);
    const err = new Error(msg);
    err.status = res.status;
    err.data = data;
    throw err;
  }
  return data;
}

function setStatus(msg, ok = true) {
  const el = document.getElementById("status");
  el.textContent = msg;
  el.className = ok ? "ok" : "err";
}

function pill(t) { return `<span class="pill ${t}">${t}</span>`; }

let players = [];
let activePlayer = "";

async function refreshHealth() {
  try {
    const h = await api("/health");
    activePlayer = h.active_player || "";
    document.getElementById("active-player").textContent =
      activePlayer ? `active: ${activePlayer}` : "(no active player set)";
    setStatus(`MA: ${h.ma_ok ? "OK" : "DOWN"} · ${h.tags} tag(s) bound`, h.ma_ok);
  } catch (e) {
    setStatus("Health check failed: " + e.message, false);
  }
}

async function refreshPlayers() {
  try {
    players = await api("/players");
  } catch (e) {
    players = [];
    setStatus("Could not fetch players: " + e.message, false);
    return;
  }
  const sel = document.getElementById("player-select");
  const bSel = document.getElementById("b-player");
  sel.innerHTML = "";
  bSel.innerHTML = '<option value="">(use active player)</option>';
  for (const p of players) {
    const text = `${p.name || p.id} ${p.available ? "" : "· offline"}`;
    sel.add(new Option(text, p.id));
    bSel.add(new Option(text, p.id));
  }
}

function prefillPlaylist(tagId) {
  document.getElementById("b-tag").value = tagId;
  document.getElementById("b-type").value = "playlist";
  document.getElementById("b-name").focus();
  setStatus("Enter the Music Assistant playlist name for " + tagId);
}

async function refreshScans() {
  let scans = [];
  try { scans = await api("/scans"); } catch (e) {
    setStatus("Could not fetch recent scans: " + e.message, false); return;
  }
  const tbody = document.querySelector("#scans-table tbody");
  tbody.innerHTML = "";
  if (!scans.length) {
    tbody.innerHTML = '<tr><td colspan="4" class="muted">No scans seen since service start.</td></tr>';
    return;
  }
  for (const s of scans) {
    const tr = document.createElement("tr");
    const details = s.error || s.uri || (s.mapping && (s.mapping.name || s.mapping.uri)) || "";
    tr.innerHTML = `
      <td><code>${s.tag_id}</code></td>
      <td>${s.status}</td>
      <td>${details}</td>
      <td>${s.status === "unmapped" ? `<button data-map-playlist="${s.tag_id}">Map playlist</button>` : ""}</td>`;
    tbody.appendChild(tr);
  }
  tbody.querySelectorAll("[data-map-playlist]").forEach(b => {
    b.onclick = () => prefillPlaylist(b.dataset.mapPlaylist);
  });
}

async function refreshTags() {
  let tags = {};
  try { tags = await api("/tags"); } catch (e) {
    setStatus("Could not fetch tags: " + e.message, false); return;
  }
  const tbody = document.querySelector("#tags-table tbody");
  tbody.innerHTML = "";
  const ids = Object.keys(tags).sort();
  if (!ids.length) {
    tbody.innerHTML = '<tr><td colspan="5" class="muted">No tags bound yet.</td></tr>';
    return;
  }
  for (const id of ids) {
    const m = tags[id];
    const tr = document.createElement("tr");
    tr.innerHTML = `
      <td><code>${id}</code></td>
      <td>${pill(m.type || "?")}</td>
      <td>${m.uri ? "<code>" + m.uri + "</code>" : (m.name || "")}</td>
      <td>${m.player_id || "<span class=\"muted\">—</span>"}</td>
      <td><button class="danger" data-del="${id}">Delete</button></td>`;
    tbody.appendChild(tr);
  }
  tbody.querySelectorAll("[data-del]").forEach(b => {
    b.onclick = async () => {
      if (!confirm(`Delete tag ${b.dataset.del}?`)) return;
      try { await api(`/tag/${encodeURIComponent(b.dataset.del)}`, { method: "DELETE" }); }
      catch (e) { setStatus(e.message, false); return; }
      setStatus("Deleted " + b.dataset.del);
      refreshTags(); refreshHealth();
    };
  });
}

document.getElementById("set-player").onclick = async () => {
  const pid = document.getElementById("player-select").value;
  if (!pid) return;
  try { await api("/player", { method: "POST", body: { player_id: pid } }); }
  catch (e) { setStatus(e.message, false); return; }
  setStatus("Active player set to " + pid);
  refreshHealth();
};

document.getElementById("refresh-players").onclick = () => refreshPlayers();

document.getElementById("bind-form").addEventListener("submit", async (ev) => {
  ev.preventDefault();
  const body = {
    type: document.getElementById("b-type").value,
  };
  const name = document.getElementById("b-name").value.trim();
  const uri = document.getElementById("b-uri").value.trim();
  const player_id = document.getElementById("b-player").value;
  if (name) body.name = name;
  if (uri) body.uri = uri;
  if (player_id) body.player_id = player_id;
  if (!body.name && !body.uri) { setStatus("Provide a name or a URI", false); return; }
  const tag = document.getElementById("b-tag").value.trim();
  try { await api(`/tag/${encodeURIComponent(tag)}`, { method: "POST", body }); }
  catch (e) { setStatus(e.message, false); return; }
  setStatus("Bound tag " + tag);
  refreshTags(); refreshHealth(); refreshScans();
});

document.getElementById("scan-form").addEventListener("submit", async (ev) => {
  ev.preventDefault();
  const tag_id = document.getElementById("s-tag").value.trim();
  if (!tag_id) return;
  try {
    const r = await api("/scan", { method: "POST", body: { tag_id } });
    setStatus(`Played → ${r.matched && r.matched.name ? r.matched.name : r.played} on ${r.player_id}`);
  } catch (e) {
    if (e.status === 404 && e.data && e.data.tag_id) {
      prefillPlaylist(e.data.tag_id);
      setStatus(`Unmapped tag ${e.data.tag_id}; enter a playlist name and save.`, false);
    } else {
      setStatus(e.message, false);
    }
  }
  refreshScans();
});

document.querySelectorAll("button[data-action]").forEach(b => {
  b.onclick = async () => {
    try {
      const r = await api(`/control/${b.dataset.action}`, { method: "POST" });
      setStatus(`${r.action} via ${r.via}`);
    } catch (e) { setStatus(e.message, false); }
  };
});

document.getElementById("token-input").value = getToken();
document.getElementById("token-set").onclick = () => {
  setToken(document.getElementById("token-input").value.trim());
  setStatus("Token saved");
  refreshHealth(); refreshPlayers(); refreshTags();
};
document.getElementById("token-clear").onclick = () => {
  setToken("");
  document.getElementById("token-input").value = "";
  setStatus("Token cleared", false);
};

(async () => {
  if (!getToken()) {
    const t = prompt("Enter X-Proxy-Token (one-time, stored in this browser only):");
    if (t) setToken(t.trim());
  }
  const params = new URLSearchParams(location.search);
  if (params.get("tag_id")) {
    prefillPlaylist(params.get("tag_id"));
  }
  await refreshHealth();
  await refreshPlayers();
  await refreshScans();
  await refreshTags();
  setInterval(refreshScans, 5000);
})();
</script>
</body>
</html>
"""


@routes.get("/")
async def web_ui(req: web.Request) -> web.Response:
    return web.Response(text=_HTML, content_type="text/html")


@routes.post("/control/{action}")
async def control(req: web.Request) -> web.Response:
    action = req.match_info["action"]
    if action not in _CONTROL_MAP:
        return web.json_response(
            {"error": f"action must be one of {sorted(_CONTROL_MAP)}"}, status=400
        )
    return await _control(req, action)


# --- bootstrap ----------------------------------------------------------------


async def _on_cleanup(app: web.Application) -> None:
    ma: MAClient | None = app.get("ma")
    if ma is not None:
        await ma._cleanup()


def _read_token(path: str, label: str) -> str | None:
    try:
        return Path(path).read_text().strip()
    except FileNotFoundError:
        LOG.warning("%s file %s not found", label, path)
    except Exception as e:
        LOG.warning("could not read %s: %s", label, e)
    return None


def make_app() -> web.Application:
    ma_token = _read_token(MA_TOKEN_FILE, "MA token")
    proxy_token = _read_token(PROXY_TOKEN_FILE, "proxy token")
    if not ma_token:
        LOG.warning("proxy will only have HEOS fallback (no MA token)")
    if not proxy_token:
        LOG.warning("proxy auth disabled (no PROXY_TOKEN_FILE)")

    app = web.Application(middlewares=[proxy_auth_middleware])
    app["ma"] = MAClient(MA_WS_URL, ma_token)
    app["heos"] = HEOSClient(HEOS_HOST, HEOS_PORT)
    app["tags"] = TagStore(TAGS_FILE)
    app["active_player"] = DEFAULT_PLAYER_ID
    app["proxy_token"] = proxy_token
    app["recent_scans"] = deque(maxlen=25)
    app["recent_tag_scans"] = {}
    app.add_routes(routes)
    app.on_cleanup.append(_on_cleanup)
    return app


def main() -> None:
    logging.basicConfig(
        level=os.environ.get("LOG_LEVEL", "INFO").upper(),
        format="%(asctime)s %(name)s %(levelname)s %(message)s",
    )
    web.run_app(make_app(), host=LISTEN_HOST, port=LISTEN_PORT)


if __name__ == "__main__":
    main()
