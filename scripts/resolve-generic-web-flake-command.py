#!/usr/bin/env python3
import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import quote

from jsonschema import Draft202012Validator, FormatChecker

ATTR_RE = re.compile(r"^(packages|apps)\.(x86_64-linux|aarch64-linux)\.[A-Za-z0-9._+-]+$")
LOCALISH_RE = re.compile(r"^(?:/|\.\.?/)|file:")
PATHISH_RE = re.compile(r"^(?:/|\.\.?/)")
SHELLISH_RE = re.compile(r"[;&|`$<>\n\r]")
PROGRAM_UNSAFE_RE = re.compile(r"[;&|`$<>\s]")


def fail(message):
    print(f"error: {message}", file=sys.stderr)
    raise SystemExit(1)


def load_json(path):
    with Path(path).open("r", encoding="utf-8") as f:
        return json.load(f)


def validate_json_schema(schema_path, payload, label):
    schema = load_json(schema_path)
    validator = Draft202012Validator(schema, format_checker=FormatChecker())
    errors = sorted(validator.iter_errors(payload), key=lambda e: list(e.path))
    if errors:
        path = ".".join(str(part) for part in errors[0].path) or "<root>"
        fail(f"{label} failed schema validation at {path}")


def source_is_localish(url):
    return isinstance(url, str) and LOCALISH_RE.search(url) is not None


def validate_source_url(source, allow_fixture_local_source):
    url = source.get("url")
    if isinstance(url, str) and "file:" in url:
        fail("source.url must not be a local path or file URL")
    if isinstance(url, str) and PATHISH_RE.search(url):
        if allow_fixture_local_source and source.get("fixtureOnly") is True:
            return
        fail("source.url must not be a local path or file URL")


def find_source(registry, source_id):
    for source in registry.get("sources", []):
        if source.get("id") == source_id:
            return source
    fail("flake.sourceId is not approved")


def find_revision(source, revision):
    for item in source.get("approvedRevisions", []):
        if item.get("rev") == revision:
            return item
    fail("flake.revision is not approved for sourceId")


def parse_attr(attr_path):
    match = ATTR_RE.fullmatch(attr_path or "")
    if not match:
        fail("server attrPath must select packages.<system>.* or apps.<system>.*")
    return match.group(1), match.group(2), attr_path


def check_args(args):
    for index, item in enumerate(args or []):
        if not isinstance(item, str) or not item:
            fail(f"server.args[{index}] must be a non-empty string")
        if SHELLISH_RE.search(item):
            fail(f"server.args[{index}] contains shell metacharacters")


def shell_quote_nix_string(value):
    return json.dumps(value)


def attr_to_nix_expr(attr_path):
    parts = attr_path.split(".")
    expr = "f"
    for part in parts:
        expr += f".{shell_quote_nix_string(part)}"
    return expr


def run_nix_hash_path(nix_bin, path):
    proc = subprocess.run([nix_bin, "--extra-experimental-features", "nix-command flakes", "hash", "path", path], text=True, capture_output=True)
    if proc.returncode != 0:
        fail("nix path hash failed")
    return (proc.stdout or "").strip()


def build_pinned_flake_ref(nix_bin, source, revision, nar_hash, allow_fixture_local_source):
    url = source.get("url")
    if isinstance(url, str) and PATHISH_RE.search(url):
        if allow_fixture_local_source and source.get("fixtureOnly") is True:
            fixture_hash = run_nix_hash_path(nix_bin, url)
            return f"path:{url}?narHash={quote(fixture_hash, safe='')}"
        fail("source.url must not be a local path or file URL")
    if isinstance(url, str) and "file:" in url:
        fail("source.url must not be a local path or file URL")
    separator = "&" if "?" in url else "?"
    return f"git+{url}{separator}rev={quote(revision, safe='')}&narHash={quote(nar_hash, safe='')}"


def run_nix(nix_bin, cmd):
    env = os.environ.copy()
    env.setdefault("HOME", "/tmp")
    env.setdefault("XDG_CACHE_HOME", "/tmp/nix-cache")
    env.setdefault("XDG_STATE_HOME", "/tmp/nix-state")
    env.setdefault("NIX_CONFIG", "use-xdg-base-directories = true")
    proc = subprocess.run([nix_bin, "--extra-experimental-features", "nix-command flakes", "--option", "use-xdg-base-directories", "true", *cmd, "--no-write-lock-file"], text=True, capture_output=True, env=env)
    if proc.returncode != 0:
        lines = [line for line in (proc.stderr or "").splitlines() if line.strip()]
        detail = lines[-1] if lines else ""
        if detail and not LOCALISH_RE.search(detail):
            fail(f"nix flake attr resolution failed: {detail[:120]}")
        fail("nix flake attr resolution failed")
    return (proc.stdout or "").strip()


def validate_store_program_string(program, label):
    if not isinstance(program, str) or not program.startswith("/nix/store/"):
        fail(f"{label} must reference a built /nix/store closure")
    if PROGRAM_UNSAFE_RE.search(program):
        fail(f"{label} contains unsafe path characters")


def validate_executable(program, label):
    validate_store_program_string(program, label)
    if not os.path.exists(program) or not os.access(program, os.X_OK):
        fail(f"{label} must exist and be executable")


def realize_app(nix_bin, program, system, realizer_shell):
    expr = (
        f"derivation {{ "
        f"name = \"homelab-app-program-realizer\"; "
        f"system = {shell_quote_nix_string(system)}; "
        f"builder = {shell_quote_nix_string(realizer_shell)}; "
        f"args = [\"-c\" \"test -x \\\"$1\\\"; mkdir -p \\\"$out\\\"; ln -s \\\"$1\\\" \\\"$out/program\\\"\" \"homelab-app-program-realizer\" {shell_quote_nix_string(program)}]; "
        f"}}"
    )
    run_nix(nix_bin, ["build", "--expr", expr, "--no-link", "--print-out-paths"])


def resolve_app(nix_bin, flake_ref, attr_path, system, realizer_shell):
    program = run_nix(nix_bin, ["eval", "--raw", f"{flake_ref}#{attr_path}.program"])
    validate_store_program_string(program, "resolved app program")
    realize_app(nix_bin, program, system, realizer_shell)
    validate_executable(program, "resolved app program")
    return program


def resolve_package(nix_bin, flake_ref, attr_path, bin_name):
    if not isinstance(bin_name, str) or not re.fullmatch(r"[A-Za-z0-9._+-]+", bin_name):
        fail("server.binName is required for package attrs")
    out_path = run_nix(nix_bin, ["build", f"{flake_ref}#{attr_path}", "--no-link", "--print-out-paths"])
    out_path = out_path.splitlines()[-1].strip() if out_path else ""
    if not out_path.startswith("/nix/store/"):
        fail("resolved package must be a built /nix/store closure")
    program = os.path.join(out_path, "bin", bin_name)
    validate_executable(program, "resolved package command")
    return program


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--settings", required=True)
    parser.add_argument("--settings-schema", required=True)
    parser.add_argument("--registry", required=True)
    parser.add_argument("--registry-schema", required=True)
    parser.add_argument("--instance", required=True)
    parser.add_argument("--instance-schema", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--nix-bin", default="nix")
    parser.add_argument("--realizer-shell", default="/bin/sh")
    parser.add_argument("--allow-fixture-local-source", action="store_true")
    args = parser.parse_args()
    validate_executable(args.realizer_shell, "realizer shell")

    settings = load_json(args.settings)
    registry = load_json(args.registry)
    instance = load_json(args.instance)
    validate_json_schema(args.settings_schema, settings, "settings")
    validate_json_schema(args.registry_schema, registry, "registry")
    validate_json_schema(args.instance_schema, instance, "instance")

    flake = settings.get("flake") or {}
    source_id = flake.get("sourceId")
    revision = flake.get("revision")
    nar_hash = flake.get("narHash")
    lock_digest = flake.get("lockDigest")
    system = flake.get("system")

    source = find_source(registry, source_id)
    validate_source_url(source, args.allow_fixture_local_source)
    approved = find_revision(source, revision)
    if approved.get("narHash") != nar_hash:
        fail("flake.narHash does not match approved revision")
    if lock_digest is not None and approved.get("lockDigest") != lock_digest:
        fail("flake.lockDigest does not match approved revision")
    if instance.get("sourceId") != source_id or instance.get("revision") != revision:
        fail("instance source/revision does not match settings flake")

    server = settings.get("server") or {}
    kind, attr_system, attr_path = parse_attr(server.get("attrPath"))
    if attr_system != system:
        fail("server attrPath system does not match flake.system")
    expected_kind = "app" if kind == "apps" else "package"
    if server.get("outputKind") and server.get("outputKind") != expected_kind:
        fail("server outputKind does not match attrPath kind")
    check_args(server.get("args") or [])

    flake_ref = build_pinned_flake_ref(args.nix_bin, source, revision, nar_hash, args.allow_fixture_local_source)
    if kind == "apps":
        program = resolve_app(args.nix_bin, flake_ref, attr_path, system, args.realizer_shell)
    else:
        program = resolve_package(args.nix_bin, flake_ref, attr_path, server.get("binName"))

    argv = [program, *(server.get("args") or [])]
    Path(args.out).write_text(json.dumps(argv, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
