#!/usr/bin/env python3
"""Synchronize Music Assistant filesystem playlists with MiniDLNA playlists.

Music Assistant's local-files provider imports and can edit root-level M3U files in
its configured music directory. MiniDLNA indexes M3U/PLS files anywhere under the
music tree and exposes them as DLNA playlist containers.

This utility treats M3U files in these locations as sync inputs:
  - <music-root>/*.m3u                         (Music Assistant filesystem playlists)
  - <music-root>/Playlists/*.m3u               (human/MiniDLNA playlist folder)
  - /var/lib/private/music-assistant/playlists/*.m3u, when readable
                                                (Music Assistant builtin playlists)

It merges playlists with the same filename stem and writes normalized M3U files
back to the requested target(s). Album-bundled M3U files in artist/album folders
are intentionally ignored to avoid polluting user playlists.

For a full round trip, provide a Music Assistant API token with
MUSIC_ASSISTANT_TOKEN or /run/secrets/music-assistant-token. When playlists
change, this script restarts MiniDLNA if requested and triggers Music Assistant's
filesystem playlist sync unless disabled with --no-sync-music-assistant.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
from dataclasses import dataclass
from pathlib import Path

AUDIO_EXTENSIONS = {".flac", ".mp3", ".m4a", ".aac", ".ogg", ".opus", ".wav"}
PLAYLIST_EXTENSIONS = {".m3u", ".m3u8"}
DEFAULT_MUSIC_ROOT = Path("/mnt/nas/media/Music")
DEFAULT_PLAYLIST_DIR_NAME = "Playlists"
DEFAULT_MA_INTERNAL_PLAYLIST_DIR = Path("/var/lib/private/music-assistant/playlists")
DEFAULT_MA_URL = "http://10.27.0.2:8095"
DEFAULT_MA_TOKEN_FILE = Path("/run/secrets/music-assistant-token")


@dataclass(frozen=True)
class TrackRef:
    path: Path
    title: str | None = None


def playlist_name_from_path(path: Path) -> str:
    return path.stem.strip()


def safe_playlist_filename(name: str) -> str:
    cleaned = re.sub(r"[\\/:*?\"<>|]+", " - ", name).strip()
    cleaned = re.sub(r"\s+", " ", cleaned)
    return f"{cleaned or 'Untitled'}.m3u"


def decode_text(path: Path) -> str:
    data = path.read_bytes()
    for enc in ("utf-8-sig", "utf-8", "latin-1"):
        try:
            return data.decode(enc)
        except UnicodeDecodeError:
            pass
    return data.decode("utf-8", errors="replace")


def resolve_track_path(raw: str, playlist_path: Path, music_root: Path) -> Path | None:
    raw = raw.strip().strip('"')
    if not raw or raw.startswith("#"):
        return None
    if "://" in raw:
        # MiniDLNA/Music Assistant filesystem playlists need local files.
        return None

    candidate = Path(raw)
    candidates: list[Path] = []
    if candidate.is_absolute():
        candidates.append(candidate)
    else:
        candidates.extend([
            (playlist_path.parent / candidate),
            (music_root / candidate),
        ])
        # Music Assistant builtin playlists commonly store paths relative to
        # their configured filesystem provider root even though the playlist
        # file itself lives under /var/lib/private/music-assistant/playlists.
        if raw.startswith("/"):
            candidates.append(music_root / raw.lstrip("/"))

    for cand in candidates:
        try:
            resolved = cand.resolve(strict=False)
        except OSError:
            resolved = cand.absolute()
        if resolved.exists() and resolved.suffix.lower() in AUDIO_EXTENSIONS:
            try:
                resolved.relative_to(music_root)
            except ValueError:
                # Keep the sync constrained to the NAS music tree.
                continue
            return resolved
    return None


def parse_m3u(path: Path, music_root: Path) -> list[TrackRef]:
    tracks: list[TrackRef] = []
    pending_title: str | None = None
    for line in decode_text(path).splitlines():
        line = line.strip()
        if not line:
            continue
        if line.startswith("#EXTINF"):
            _, _, title = line.partition(",")
            pending_title = title.strip() or None
            continue
        if line.startswith("#"):
            continue
        resolved = resolve_track_path(line, path, music_root)
        if resolved:
            tracks.append(TrackRef(resolved, pending_title))
        else:
            print(f"WARN: skipping unresolved playlist entry in {path}: {line}", file=sys.stderr)
        pending_title = None
    return tracks


def add_playlist_sources(sources: list[Path], directory: Path, label: str) -> None:
    if not directory.exists():
        return
    try:
        children = sorted(directory.iterdir())
    except PermissionError:
        print(f"WARN: cannot read {label} playlist dir {directory}; try running with sudo", file=sys.stderr)
        return
    for child in children:
        if child.is_file() and child.suffix.lower() in PLAYLIST_EXTENSIONS and not child.name.startswith("._"):
            sources.append(child)


def discover_source_playlists(
    music_root: Path,
    playlist_dir: Path,
    ma_internal_playlist_dir: Path | None,
) -> list[Path]:
    sources: list[Path] = []
    add_playlist_sources(sources, music_root, "music-root")
    add_playlist_sources(sources, playlist_dir, "playlist-dir")
    if ma_internal_playlist_dir is not None:
        add_playlist_sources(sources, ma_internal_playlist_dir, "Music Assistant internal")
    return sources


def write_m3u(path: Path, tracks: list[TrackRef], music_root: Path, dry_run: bool) -> bool:
    lines = ["#EXTM3U"]
    for track in tracks:
        title = track.title or track.path.stem
        lines.append(f"#EXTINF:-1,{title}")
        rel = os.path.relpath(track.path, path.parent)
        lines.append(rel)
    content = "\n".join(lines) + "\n"
    old = path.read_text(encoding="utf-8", errors="replace") if path.exists() else None
    if old == content:
        return False
    if dry_run:
        print(f"DRY-RUN: would write {path} ({len(tracks)} tracks)")
        return True
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(content, encoding="utf-8")
    tmp.replace(path)
    path.chmod(0o664)
    print(f"wrote {path} ({len(tracks)} tracks)")
    return True


def maybe_restart_minidlna(enabled: bool, dry_run: bool) -> None:
    if not enabled:
        return
    if dry_run:
        print("DRY-RUN: would restart minidlna.service")
        return
    subprocess.run(["sudo", "-n", "systemctl", "restart", "minidlna.service"], check=True)
    print("restarted minidlna.service")


def read_token(token_file: Path | None) -> str | None:
    token = os.environ.get("MUSIC_ASSISTANT_TOKEN", "").strip()
    if token:
        return token
    if token_file is not None and token_file.exists():
        return token_file.read_text(encoding="utf-8").strip()
    return None


def call_music_assistant_api(base_url: str, token: str, command: str, args: dict[str, object]) -> object:
    payload = json.dumps({"command": command, "args": args}).encode("utf-8")
    request = urllib.request.Request(
        base_url.rstrip("/") + "/api",
        data=payload,
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
        },
        method="POST",
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.loads(response.read().decode("utf-8"))


def maybe_sync_music_assistant(
    enabled: bool,
    dry_run: bool,
    base_url: str,
    token_file: Path | None,
    provider: str,
    wait: bool,
) -> None:
    if not enabled:
        return
    if dry_run:
        print(f"DRY-RUN: would trigger Music Assistant playlist sync for {provider}")
        return
    token = read_token(token_file)
    if not token:
        token_hint = str(token_file) if token_file is not None else "--music-assistant-token-file"
        print(
            "WARN: Music Assistant sync requested but no token was provided; "
            f"set MUSIC_ASSISTANT_TOKEN or create {token_hint}",
            file=sys.stderr,
        )
        return
    try:
        result = call_music_assistant_api(
            base_url,
            token,
            "music/sync",
            {"media_types": ["playlist"], "providers": [provider]},
        )
    except urllib.error.HTTPError as err:
        body = err.read().decode("utf-8", errors="replace")
        raise SystemExit(f"Music Assistant sync failed: HTTP {err.code}: {body}") from err
    print(f"triggered Music Assistant playlist sync for {provider}")
    if isinstance(result, list):
        for task in result:
            if isinstance(task, dict) and task.get("name"):
                print(f"  {task['name']}: {task.get('status', 'unknown')}")
    if wait:
        # The API call starts a background task; the cheap, reliable wait is a
        # short grace period before callers query the MA library.
        time.sleep(5)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--music-root", type=Path, default=DEFAULT_MUSIC_ROOT)
    parser.add_argument("--playlist-dir-name", default=DEFAULT_PLAYLIST_DIR_NAME)
    parser.add_argument(
        "--ma-internal-playlist-dir",
        type=Path,
        default=DEFAULT_MA_INTERNAL_PLAYLIST_DIR,
        help=(
            "Music Assistant builtin playlist directory to include as a source. "
            "Use --no-include-ma-internal to disable. Reading this usually requires sudo."
        ),
    )
    parser.add_argument(
        "--include-ma-internal",
        dest="include_ma_internal",
        action="store_true",
        default=True,
        help="Include Music Assistant builtin playlists as sync sources when readable (default).",
    )
    parser.add_argument(
        "--no-include-ma-internal",
        dest="include_ma_internal",
        action="store_false",
        help="Do not read /var/lib/private/music-assistant/playlists.",
    )
    parser.add_argument(
        "--target",
        choices=("root", "playlist-dir", "both"),
        default="root",
        help=(
            "Where to write merged playlists. 'root' is Music Assistant editable; "
            "'playlist-dir' keeps files under Music/Playlists for humans; 'both' mirrors."
        ),
    )
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument(
        "--prune-non-target",
        action="store_true",
        help="After a successful write, remove same-named source playlist copies outside the selected target location(s).",
    )
    parser.add_argument("--restart-minidlna", action="store_true")
    parser.add_argument(
        "--sync-music-assistant",
        dest="sync_music_assistant",
        action="store_true",
        default=True,
        help="Trigger Music Assistant filesystem playlist sync after playlist changes (default).",
    )
    parser.add_argument(
        "--no-sync-music-assistant",
        dest="sync_music_assistant",
        action="store_false",
        help="Do not trigger Music Assistant filesystem playlist sync.",
    )
    parser.add_argument("--music-assistant-url", default=DEFAULT_MA_URL)
    parser.add_argument("--music-assistant-provider", default="filesystem_local--LLotuwbh")
    parser.add_argument(
        "--music-assistant-token-file",
        type=Path,
        default=DEFAULT_MA_TOKEN_FILE,
        help=(
            "File containing a Music Assistant API token "
            f"(default: {DEFAULT_MA_TOKEN_FILE}). MUSIC_ASSISTANT_TOKEN takes precedence."
        ),
    )
    parser.add_argument(
        "--wait-music-assistant",
        action="store_true",
        help="Wait briefly after triggering Music Assistant sync before exiting.",
    )
    args = parser.parse_args()

    music_root = args.music_root.resolve()
    playlist_dir = music_root / args.playlist_dir_name
    ma_internal_playlist_dir = (
        args.ma_internal_playlist_dir.resolve() if args.include_ma_internal else None
    )
    sources = discover_source_playlists(music_root, playlist_dir, ma_internal_playlist_dir)
    if not sources:
        print(f"No source playlists found under {music_root} or {playlist_dir}")
        return 0

    merged: dict[str, list[TrackRef]] = {}
    seen: dict[str, set[Path]] = {}
    for src in sources:
        name = playlist_name_from_path(src)
        merged.setdefault(name, [])
        seen.setdefault(name, set())
        tracks = parse_m3u(src, music_root)
        print(f"read {src} ({len(tracks)} resolved tracks) as playlist '{name}'")
        for track in tracks:
            if track.path not in seen[name]:
                merged[name].append(track)
                seen[name].add(track.path)

    source_by_name: dict[str, list[Path]] = {}
    for src in sources:
        source_by_name.setdefault(playlist_name_from_path(src), []).append(src)

    wrote_any = False
    for name, tracks in sorted(merged.items(), key=lambda item: item[0].lower()):
        if not tracks:
            print(f"skip {name}: no resolved tracks")
            continue
        filename = safe_playlist_filename(name)
        targets: list[Path] = []
        if args.target in ("root", "both"):
            targets.append(music_root / filename)
        if args.target in ("playlist-dir", "both"):
            targets.append(playlist_dir / filename)
        for target in targets:
            wrote_any = write_m3u(target, tracks, music_root, args.dry_run) or wrote_any
        if args.prune_non_target and tracks:
            target_set = {target.resolve(strict=False) for target in targets}
            for src in source_by_name.get(name, []):
                resolved_src = src.resolve(strict=False)
                if resolved_src in target_set:
                    continue
                if args.dry_run:
                    print(f"DRY-RUN: would remove non-target copy {src}")
                else:
                    src.unlink(missing_ok=True)
                    print(f"removed non-target copy {src}")
                    wrote_any = True

    if wrote_any:
        maybe_restart_minidlna(args.restart_minidlna, args.dry_run)
        maybe_sync_music_assistant(
            args.sync_music_assistant,
            args.dry_run,
            args.music_assistant_url,
            args.music_assistant_token_file,
            args.music_assistant_provider,
            args.wait_music_assistant,
        )
    else:
        print("no playlist changes; not restarting MiniDLNA or syncing Music Assistant")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
