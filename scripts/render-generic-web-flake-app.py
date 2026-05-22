#!/usr/bin/env python3
import argparse
import json
import re
import sys
from pathlib import Path

from jsonschema import Draft202012Validator, FormatChecker

IDENTIFIER_RE = re.compile(r"^[a-z0-9]+(?:[._-][a-z0-9]+)*$")
ATTR_RE = re.compile(r"^(packages|apps)\.(x86_64-linux|aarch64-linux)\.[A-Za-z0-9._+-]+$")
PACKAGE_ATTR_RE = re.compile(r"^packages\.(x86_64-linux|aarch64-linux)\.[A-Za-z0-9._+-]+$")
LOCALISH_RE = re.compile(r"^(?:/|\.\.?/)|file:")
SHELLISH_RE = re.compile(r"[;&|`$<>\n\r]")


def fail(message):
    print(f"error: {message}", file=sys.stderr)
    raise SystemExit(1)


def load_json(path):
    with Path(path).open("r", encoding="utf-8") as f:
        return json.load(f)


def validate_no_localish(value, field):
    if isinstance(value, str) and LOCALISH_RE.search(value):
        fail(f"{field} must not be a local path or file URL")


def validate_json_schema(schema_path, payload, label):
    schema = load_json(schema_path)
    validator = Draft202012Validator(schema, format_checker=FormatChecker())
    errors = sorted(validator.iter_errors(payload), key=lambda e: list(e.path))
    if errors:
        path = ".".join(str(part) for part in errors[0].path) or "<root>"
        fail(f"{label} failed schema validation at {path}")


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


def attr_system(attr_path):
    match = ATTR_RE.fullmatch(attr_path or "")
    if not match:
        fail("invalid flake attrPath")
    return match.group(1), match.group(2)


def check_argv(argv):
    if not isinstance(argv, list) or not argv:
        fail("resolvedCommand must be a non-empty argv array")
    for index, item in enumerate(argv):
        if not isinstance(item, str) or not item:
            fail(f"resolvedCommand[{index}] must be a non-empty string")
        if SHELLISH_RE.search(item):
            fail(f"resolvedCommand[{index}] contains shell metacharacters")
    if not argv[0].startswith("/nix/store/"):
        fail("resolvedCommand[0] must reference a built /nix/store closure")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--settings", required=True)
    parser.add_argument("--settings-schema", required=True)
    parser.add_argument("--registry", required=True)
    parser.add_argument("--registry-schema", required=True)
    parser.add_argument("--instance", required=True)
    parser.add_argument("--instance-schema", required=True)
    parser.add_argument("--resolved-command", required=True, help="test-only trusted argv JSON file for the already-built server closure")
    parser.add_argument("--out", required=True)
    args = parser.parse_args()

    settings = load_json(args.settings)
    registry = load_json(args.registry)
    instance = load_json(args.instance)
    validate_json_schema(args.settings_schema, settings, "settings")
    validate_json_schema(args.registry_schema, registry, "registry")
    validate_json_schema(args.instance_schema, instance, "instance")
    resolved_command = load_json(args.resolved_command)

    flake = settings.get("flake") or {}
    source_id = flake.get("sourceId")
    revision = flake.get("revision")
    nar_hash = flake.get("narHash")
    lock_digest = flake.get("lockDigest")
    system = flake.get("system")

    source = find_source(registry, source_id)
    validate_no_localish(source.get("url"), "source.url")
    approved = find_revision(source, revision)
    if approved.get("narHash") != nar_hash:
        fail("flake.narHash does not match approved revision")
    if lock_digest is not None and approved.get("lockDigest") != lock_digest:
        fail("flake.lockDigest does not match approved revision")

    if instance.get("sourceId") != source_id or instance.get("revision") != revision:
        fail("instance source/revision does not match settings flake")

    server = settings.get("server") or {}
    server_attr = server.get("attrPath")
    output_kind, server_system = attr_system(server_attr)
    if server_system != system:
        fail("server attrPath system does not match flake.system")
    if server.get("outputKind") and server.get("outputKind") != ("app" if output_kind == "apps" else "package"):
        fail("server outputKind does not match attrPath kind")

    frontend = settings.get("frontend") or None
    if frontend is not None:
        frontend_attr = frontend.get("attrPath")
        if not PACKAGE_ATTR_RE.fullmatch(frontend_attr or ""):
            fail("frontend attrPath must select packages.<system>.*")
        _, frontend_system = attr_system(frontend_attr)
        if frontend_system != system:
            fail("frontend attrPath system does not match flake.system")

    check_argv(resolved_command)

    secret_refs = []
    bindings = instance.get("logicalSecrets") or {}
    for item in settings.get("logicalSecrets", []) or []:
        logical_name = item.get("name")
        if logical_name not in bindings:
            fail("logical secret missing from instance bindings")
        secret_refs.append({"logicalName": logical_name, "secretId": bindings[logical_name]})

    state_dirs = settings.get("stateDirs", []) or []
    db = settings.get("db") or None
    if db and db.get("type") == "sqlite":
        declared = {item.get("logicalName") for item in state_dirs}
        if db.get("stateDir") not in declared:
            fail("sqlite db.stateDir must reference declared stateDirs")

    publish = settings.get("publish") or {}
    access = publish.get("access", "lan")
    if access == "public":
        fail("public publish is not supported in this renderer slice")

    service = {
        "name": "server",
        "runtime": {
            "type": "package-command",
            "command": resolved_command,
            "source": {
                "type": "nix-flake",
                "sourceId": source_id,
                "revision": revision,
                "narHash": nar_hash,
                "attrPath": server_attr,
                "outputKind": "app" if output_kind == "apps" else "package",
            },
        },
        "ports": [{"name": "http", "containerPort": server["port"], "protocol": "tcp"}],
    }
    if lock_digest is not None:
        service["runtime"]["source"]["lockDigest"] = lock_digest
    if state_dirs:
        service["stateDirs"] = state_dirs
    if secret_refs:
        service["secretRefs"] = secret_refs

    health = settings.get("health") or {}
    ir = {
        "apiVersion": "extension-ir/v1alpha1",
        "kind": "ExtensionIR",
        "instanceId": instance["instanceId"],
        "services": [service],
        "healthChecks": [{
            "type": "http",
            "service": "server",
            "portName": "http",
            "path": health.get("path", "/"),
            "expect": health.get("expect", 200),
        }],
        "publishRequests": [{
            "host": publish["host"],
            "service": "server",
            "portName": "http",
            "access": access,
        }],
    }
    if "path" in publish:
        ir["publishRequests"][0]["path"] = publish["path"]
    if "websockets" in publish:
        ir["publishRequests"][0]["websockets"] = publish["websockets"]
    if state_dirs:
        ir["backupItems"] = [
            {"service": "server", "stateDir": item["logicalName"], "recoveryNote": f"restore {item['logicalName']} state before starting service"}
            for item in state_dirs
        ]

    Path(args.out).write_text(json.dumps(ir, indent=2, sort_keys=True) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
