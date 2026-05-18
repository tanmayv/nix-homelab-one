#!/usr/bin/env python3
import json
import os
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path


ALLOWED_ROOT = Path("/mnt/nas/media/Music").resolve(strict=False)
LISTEN_HOST = os.environ.get("PLAYLIST_LISTEN_HOST", "127.0.0.1")
LISTEN_PORT = int(os.environ.get("PLAYLIST_LISTEN_PORT", "18110"))
MEDIA_ROOT = Path(os.environ.get("MUSIC_LIBRARY_ROOT", "/mnt/nas/media/Music")).resolve(strict=False)
PLAYLIST_OUTPUT_DIR = Path(os.environ.get("PLAYLIST_OUTPUT_DIR", "/mnt/nas/media/Music")).resolve(strict=False)
PLAYLIST_CANARY_MODE = os.environ.get("PLAYLIST_CANARY_MODE", "metadata-only")
PLAYLIST_STATE_DIR = os.environ.get("PLAYLIST_STATE_DIR", "")


def ensure_under_allowed_root(path: Path, label: str) -> None:
    if path != ALLOWED_ROOT and ALLOWED_ROOT not in path.parents:
        raise SystemExit(f"{label} must stay under {ALLOWED_ROOT}, got {path}")


def health_payload() -> dict:
    return {
        "ok": True,
        "mode": PLAYLIST_CANARY_MODE,
        "mediaRoot": str(MEDIA_ROOT),
        "playlistOutputDir": str(PLAYLIST_OUTPUT_DIR),
        "stateDir": PLAYLIST_STATE_DIR,
    }


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/healthz":
            self.send_response(404)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.end_headers()
            self.wfile.write(b"not found")
            return
        payload = json.dumps(health_payload()).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def log_message(self, fmt, *args):
        return


if __name__ == "__main__":
    ensure_under_allowed_root(MEDIA_ROOT, "MUSIC_LIBRARY_ROOT")
    ensure_under_allowed_root(PLAYLIST_OUTPUT_DIR, "PLAYLIST_OUTPUT_DIR")
    if PLAYLIST_CANARY_MODE not in {"metadata-only", "dry-run"}:
        raise SystemExit(f"unsupported PLAYLIST_CANARY_MODE: {PLAYLIST_CANARY_MODE}")
    if PLAYLIST_STATE_DIR:
        Path(PLAYLIST_STATE_DIR).mkdir(parents=True, exist_ok=True)
    try:
        ThreadingHTTPServer((LISTEN_HOST, LISTEN_PORT), Handler).serve_forever()
    except KeyboardInterrupt:
        sys.exit(0)
