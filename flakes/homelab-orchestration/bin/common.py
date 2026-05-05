import json
import os
import pathlib
import re
import subprocess
import fcntl
import tempfile
import hashlib
from datetime import datetime, timedelta, timezone

CONFIG_PATH_DEFAULT = "/etc/homelab-deployd/config.json"
STATE_FILE_NAME = "state.json"


def utcnow_iso():
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat()


def load_json(path, default=None):
    p = pathlib.Path(path)
    if not p.exists() or p.stat().st_size == 0:
        return default if default is not None else {}
    with p.open("r", encoding="utf-8") as f:
        return json.load(f)


def write_json_atomic(path, payload):
    path = pathlib.Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", delete=False, dir=str(path.parent), encoding="utf-8") as f:
        json.dump(payload, f, indent=2, sort_keys=True)
        f.write("\n")
        tmp = f.name
    os.replace(tmp, path)


def run(cmd, check=True, capture_output=True):
    return subprocess.run(cmd, check=check, text=True, capture_output=capture_output)


def realpath(path):
    return str(pathlib.Path(path).resolve())


def profile_link_info():
    profile = pathlib.Path("/nix/var/nix/profiles/system")
    current_system = pathlib.Path("/run/current-system")

    profile_link = None
    system_path = None
    generation = None

    if profile.exists():
        try:
            profile_link = realpath(profile)
            system_path = realpath(profile_link)
        except Exception:
            profile_link = None
            system_path = None

    if profile_link is None and current_system.exists():
        try:
            system_path = realpath(current_system)
        except Exception:
            system_path = None

    if profile_link is not None:
        match = re.search(r"system-(\d+)-link$", profile_link)
        if match:
            generation = int(match.group(1))

    if generation is None and system_path is not None:
        try:
            proc = subprocess.run(
                ["nix-env", "--list-generations", "-p", "/nix/var/nix/profiles/system"],
                text=True,
                capture_output=True,
                check=False,
            )
            for line in proc.stdout.splitlines():
                gen_match = re.match(r"\s*(\d+)\s+", line)
                if gen_match:
                    generation = int(gen_match.group(1))
        except Exception:
            generation = None

    return {
        "generation": generation,
        "profileLink": profile_link,
        "systemPath": system_path,
        "currentSystemPath": realpath(current_system) if current_system.exists() else None,
    }


def state_file(state_dir):
    return str(pathlib.Path(state_dir) / STATE_FILE_NAME)


def deployment_file(state_dir, deployment_id):
    return str(pathlib.Path(state_dir) / "deployments" / f"{deployment_id}.json")


def ensure_state_dirs(state_dir):
    for name in ["", "deployments", "logs", "rollback"]:
        pathlib.Path(state_dir, name).mkdir(parents=True, exist_ok=True)


def load_effective_config(cli_config_path=None):
    cfg = load_json(cli_config_path or CONFIG_PATH_DEFAULT, default={})
    cfg.setdefault("stateDir", "/var/lib/homelab-deployd")
    cfg.setdefault("confirmationTimeout", "10m")
    cfg.setdefault("allowedFlakePaths", ["/etc/nixos"])
    cfg.setdefault("healthProfiles", ["base"])
    cfg.setdefault("autoConfirm", False)
    cfg.setdefault("hostName", None)
    cfg.setdefault("health", {})
    cfg.setdefault("commands", {})
    return cfg


def merge_runtime_config(config, args):
    merged = dict(config)
    if getattr(args, "state_dir", None):
        merged["stateDir"] = args.state_dir
    if getattr(args, "timeout", None):
        merged["confirmationTimeout"] = args.timeout
    if getattr(args, "host", None):
        merged["hostName"] = args.host
    if getattr(args, "health_profiles", None):
        merged["healthProfiles"] = args.health_profiles
    if getattr(args, "auto_confirm", None) is not None:
        merged["autoConfirm"] = args.auto_confirm
    return merged


def active_system_path(info):
    return info.get("profileLink") or info.get("currentSystemPath") or info.get("systemPath")


def default_state(config):
    current = profile_link_info()
    return {
        "status": "idle",
        "updatedAt": utcnow_iso(),
        "stableGeneration": current["generation"],
        "stablePath": active_system_path(current),
        "candidateGeneration": None,
        "candidatePath": None,
        "deploymentId": None,
        "rollbackDeadline": None,
        "rollbackUnit": None,
        "flake": None,
        "hostName": config.get("hostName"),
        "startedAt": None,
        "confirmedAt": None,
        "rolledBackAt": None,
        "rollbackReason": None,
        "lastError": None,
        "lastHealthReport": None,
    }


def parse_duration_to_seconds(value):
    if value is None:
        return None
    value = value.strip()
    match = re.fullmatch(r"(\d+)([smhd]?)", value)
    if not match:
        raise ValueError(f"Unsupported duration format: {value}")
    amount = int(match.group(1))
    unit = match.group(2) or "s"
    factor = {
        "s": 1,
        "m": 60,
        "h": 3600,
        "d": 86400,
    }[unit]
    return amount * factor


def deadline_from_now(duration):
    seconds = parse_duration_to_seconds(duration)
    return (datetime.now(timezone.utc) + timedelta(seconds=seconds)).replace(microsecond=0).isoformat()


def sanitize_unit_suffix(value):
    value = re.sub(r"[^A-Za-z0-9_.:-]", "-", value)
    value = value.strip(".-")
    return value or "deployment"


def rollback_unit_name(deployment_id):
    digest = hashlib.sha256(deployment_id.encode("utf-8")).hexdigest()[:8]
    prefix = sanitize_unit_suffix(deployment_id)[:40]
    return f"homelab-rollback-{prefix}-{digest}"


def load_state(config):
    ensure_state_dirs(config["stateDir"])
    state_path = state_file(config["stateDir"])
    state = load_json(state_path, default=None)
    required_keys = {"status", "stableGeneration", "stablePath"}
    if state is None or not isinstance(state, dict) or not required_keys.issubset(state.keys()):
        state = default_state(config)
        write_json_atomic(state_path, state)
    return state


def save_state(config, state):
    state["updatedAt"] = utcnow_iso()
    write_json_atomic(state_file(config["stateDir"]), state)


def save_deployment_record(config, deployment_id, payload):
    write_json_atomic(deployment_file(config["stateDir"], deployment_id), payload)


def fail_json(message, code=1, extra=None):
    payload = {"ok": False, "error": message}
    if extra:
        payload.update(extra)
    print(json.dumps(payload, indent=2, sort_keys=True))
    raise SystemExit(code)


def print_json(payload):
    print(json.dumps(payload, indent=2, sort_keys=True))


class FileLock:
    def __init__(self, path):
        self.path = path
        self.fd = None

    def __enter__(self):
        pathlib.Path(self.path).parent.mkdir(parents=True, exist_ok=True)
        self.fd = open(self.path, "w", encoding="utf-8")
        fcntl.flock(self.fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return self.fd

    def __exit__(self, exc_type, exc, tb):
        if self.fd is not None:
            fcntl.flock(self.fd, fcntl.LOCK_UN)
            self.fd.close()


def allowed_flake_path(config, flake):
    if flake is None:
        return True
    if not flake.startswith("/"):
        return False
    resolved = realpath(flake)
    allowed = [realpath(p) for p in config.get("allowedFlakePaths", [])]
    return any(resolved == p or resolved.startswith(p + "/") for p in allowed)
