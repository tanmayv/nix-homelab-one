#!/usr/bin/env python3
import argparse
import datetime
import hashlib
import html
import ipaddress
import json
import os
import re
import subprocess
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

try:
    from jsonschema import Draft202012Validator, FormatChecker
except ImportError:  # pragma: no cover - service packaging should provide jsonschema
    Draft202012Validator = None
    FormatChecker = None

SSH_KEY_RE = re.compile(r"^(ssh-(ed25519|rsa)|ecdsa-sha2-nistp(256|384|521)) [A-Za-z0-9+/=]+(?: .*)?$")
DOMAIN_LABEL_RE = re.compile(r"^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$")
EMAIL_RE = re.compile(r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+$")
IDENTIFIER_RE = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*$")
LOGICAL_SECRET_RE = re.compile(r"^[a-z0-9]+(?:[._-][a-z0-9]+)*$")
REVISION_RE = re.compile(r"^[0-9a-f]{40}$")
ANSI_ESCAPE_RE = re.compile(r"\x1B(?:[@-Z\\-_]|\[[0-?]*[ -/]*[@-~])")
AUTHORIZATION_RE = re.compile(r"(?i)(authorization\s*[:=]\s*)([^\n]+)")
BEARER_RE = re.compile(r"(?i)\bbearer\s+[A-Za-z0-9._~+/=-]+\b")
TOKEN_VALUE_RE = re.compile(r"(?i)\b(token(?:[_-]?\w*)?|api[_-]?key|access[_-]?token|auth[_-]?token)\b(\s*[:=]\s*)([^\s,;\"']+)")
RUN_SECRETS_RE = re.compile(r"/run/secrets(?:/[^\s\"'`]+)?")
DSN_RE = re.compile(r"(?i)(postgres(?:ql)?://|mysql://|mongodb://|redis://|sqlite:|://[^/@\s]+:[^/@\s]+@)")
NIX_STORE_RE = re.compile(r"/nix/store/[A-Za-z0-9]{32}-[^\s\"'`]+")
MAX_DNS_UPSTREAM_SERVERS = 8
MAX_SERVICE_LOG_LINES = 200
MAX_SERVICE_LOG_BYTES = 16 * 1024
MAX_EXTENSION_REQUEST_BYTES = 16 * 1024
MAX_EXTENSION_ROLLBACK_REASON_LENGTH = 120
DISALLOWED_REQUEST_KEY_PARTS = (
    "token",
    "secret",
    "password",
    "apikey",
    "accesstoken",
    "authtoken",
    "authorization",
    "bearer",
    "privatekey",
)
EXTENSION_ACTIVE_DEPLOYMENT_STATES = {
    "candidate_requested",
    "candidate",
    "building",
    "switching",
    "verifying",
    "awaiting_confirmation",
    "rollback_pending",
}
ALLOWED_EXTENSION_REQUEST_FIELDS = {
    "apiVersion",
    "kind",
    "requestId",
    "mode",
    "enabled",
    "targetHost",
    "sourceId",
    "revision",
    "packId",
    "instanceId",
    "settings",
    "logicalSecrets",
    "publish",
    "operatorPolicy",
}


def load_json(path):
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def parse_leases(path):
    if not os.path.exists(path):
        return []
    leases = []
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        for line in f:
            parts = line.strip().split()
            if len(parts) < 5:
                continue
            expires, mac, ip, hostname, client_id = parts[:5]
            leases.append(
                {
                    "expires": expires,
                    "mac": mac,
                    "ip": ip,
                    "hostname": None if hostname == "*" else hostname,
                    "clientId": None if client_id == "*" else client_id,
                }
            )
    return leases


def run_json(cmd):
    proc = subprocess.run(cmd, text=True, capture_output=True)
    stdout = (proc.stdout or "").strip()
    stderr = (proc.stderr or "").strip()
    payload = None
    if stdout:
        try:
            payload = json.loads(stdout)
        except json.JSONDecodeError:
            payload = {"raw": stdout}
    return {
        "ok": proc.returncode == 0,
        "returncode": proc.returncode,
        "stdout": payload,
        "stderr": stderr,
    }


def request_deployd(deployd_bin, action, params=None):
    cmd = [deployd_bin, "request", "--action", action]
    if params is not None:
        cmd += ["--params", json.dumps(params)]
    result = run_json(cmd)
    if result["stdout"] is not None:
        return result["stdout"]
    return result


def sync_secret_inventory(cfg):
    inventory = cfg.get("secretInventory", {})
    secrets_dir = cfg.get("aiSecretsDirectory")
    for item in inventory.values():
        secret_path = item.get("path")
        file_name = item.get("fileName")
        if secret_path:
            item["exists"] = os.path.exists(secret_path)
        elif secrets_dir and file_name:
            item["exists"] = os.path.exists(os.path.join(secrets_dir, file_name))
    cfg["pendingSecrets"] = sorted(name for name, item in inventory.items() if not item.get("exists", False))
    return inventory


def public_secret_inventory(cfg):
    inventory = {}
    for name, item in sync_secret_inventory(cfg).items():
        inventory[name] = {
            "app": item.get("app"),
            "description": item.get("description"),
            "requestedBy": item.get("requestedBy"),
            "exists": bool(item.get("exists", False)),
        }
    return inventory


def parse_service_log_lines(raw_value):
    try:
        lines = int(raw_value)
    except (TypeError, ValueError):
        return 50
    if lines < 1:
        return 1
    if lines > MAX_SERVICE_LOG_LINES:
        return MAX_SERVICE_LOG_LINES
    return lines


def sanitize_service_log_text(text):
    if not isinstance(text, str):
        return ""
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    text = ANSI_ESCAPE_RE.sub("", text)
    text = "".join(ch for ch in text if ch in {"\n", "\t"} or ord(ch) >= 32)
    text = AUTHORIZATION_RE.sub("[REDACTED_HEADER]", text)
    text = BEARER_RE.sub("[REDACTED_BEARER]", text)
    text = TOKEN_VALUE_RE.sub("[REDACTED_TOKEN]", text)
    text = RUN_SECRETS_RE.sub("[REDACTED_SECRET_PATH]", text)
    text = NIX_STORE_RE.sub("[REDACTED_NIX_STORE_PATH]", text)
    data = text.encode("utf-8")
    if len(data) > MAX_SERVICE_LOG_BYTES:
        text = data[:MAX_SERVICE_LOG_BYTES].decode("utf-8", errors="ignore").rstrip() + "\n[truncated]"
    return text


def get_nested(data, path, default=None):
    cur = data
    for part in path:
        if not isinstance(cur, dict) or part not in cur:
            return default
        cur = cur[part]
    return cur


def is_valid_domain(value):
    if not isinstance(value, str):
        return False
    value = value.strip().rstrip(".")
    if not value or len(value) > 253:
        return False
    labels = value.split(".")
    return all(label and DOMAIN_LABEL_RE.fullmatch(label) for label in labels)


def is_valid_email(value):
    return isinstance(value, str) and EMAIL_RE.fullmatch(value.strip()) is not None


def is_valid_ipv4(value):
    try:
        ipaddress.IPv4Address(value)
        return True
    except Exception:
        return False


def is_valid_ip_or_host(value):
    if not isinstance(value, str):
        return False
    value = value.strip()
    if not value:
        return False
    try:
        ipaddress.ip_address(value)
        return True
    except Exception:
        return is_valid_domain(value)


def parse_optional_string(value, field_name):
    if value is None:
        return None, None
    if not isinstance(value, str):
        return None, f"{field_name} must be a string or null"
    value = value.strip()
    return (value or None), None


def normalized_network_config(raw_network=None):
    raw_network = raw_network or {}
    return {
        "domain": {
            "base": get_nested(raw_network, ["domain", "base"]),
        },
        "acme": {
            "email": get_nested(raw_network, ["acme", "email"]),
        },
        "dns": {
            "upstreamServers": get_nested(raw_network, ["dns", "upstreamServers"]),
        },
        "cloudflare": {
            "zone": get_nested(raw_network, ["cloudflare", "zone"]),
            "publicDnsAddress": get_nested(raw_network, ["cloudflare", "publicDnsAddress"]),
            "publicProxied": get_nested(raw_network, ["cloudflare", "publicProxied"]),
        },
        "cloudflared": {
            "enable": get_nested(raw_network, ["cloudflared", "enable"]),
            "tunnelName": get_nested(raw_network, ["cloudflared", "tunnelName"]),
            "tokenSecretRequest": get_nested(raw_network, ["cloudflared", "tokenSecretRequest"]),
        },
    }


def compact_network_config(network):
    out = {}

    if get_nested(network, ["domain", "base"]) is not None:
        out.setdefault("domain", {})["base"] = network["domain"]["base"]
    if get_nested(network, ["acme", "email"]) is not None:
        out.setdefault("acme", {})["email"] = network["acme"]["email"]
    if get_nested(network, ["dns", "upstreamServers"]) is not None:
        out.setdefault("dns", {})["upstreamServers"] = network["dns"]["upstreamServers"]

    if get_nested(network, ["cloudflare", "zone"]) is not None:
        out.setdefault("cloudflare", {})["zone"] = network["cloudflare"]["zone"]
    if get_nested(network, ["cloudflare", "publicDnsAddress"]) is not None:
        out.setdefault("cloudflare", {})["publicDnsAddress"] = network["cloudflare"]["publicDnsAddress"]
    if get_nested(network, ["cloudflare", "publicProxied"]) is not None:
        out.setdefault("cloudflare", {})["publicProxied"] = network["cloudflare"]["publicProxied"]

    if get_nested(network, ["cloudflared", "enable"]) is not None:
        out.setdefault("cloudflared", {})["enable"] = network["cloudflared"]["enable"]
    if get_nested(network, ["cloudflared", "tunnelName"]) is not None:
        out.setdefault("cloudflared", {})["tunnelName"] = network["cloudflared"]["tunnelName"]
    if get_nested(network, ["cloudflared", "tokenSecretRequest"]) is not None:
        out.setdefault("cloudflared", {})["tokenSecretRequest"] = network["cloudflared"]["tokenSecretRequest"]

    return out


def effective_domain_for_host(host_cfg):
    network_domain = get_nested(host_cfg, ["network", "domain", "base"])
    if isinstance(network_domain, str) and network_domain.strip():
        return network_domain.strip()
    legacy_domain = host_cfg.get("domain")
    if isinstance(legacy_domain, str) and legacy_domain.strip():
        return legacy_domain.strip()
    return None


def normalized_ssh_config(host_cfg, managed_users):
    ssh_cfg = host_cfg.get("ssh") or {}
    normalized = {}
    for user in managed_users:
        user_cfg = ssh_cfg.get(user) or {}
        normalized[user] = {
            "authorizedKeys": list(user_cfg.get("authorizedKeys") or []),
        }
    for user, user_cfg in ssh_cfg.items():
        normalized.setdefault(user, {"authorizedKeys": list((user_cfg or {}).get("authorizedKeys") or [])})
    return normalized


def public_host_user_managed(cfg, host_cfg):
    return {
        "domain": effective_domain_for_host(host_cfg),
        "legacyDomain": host_cfg.get("domain"),
        "network": normalized_network_config(host_cfg.get("network") or {}),
        "ssh": normalized_ssh_config(host_cfg, cfg.get("managedUsers", [])),
    }


def validate_network_payload(body, existing_network=None):
    payload = body.get("network") if isinstance(body, dict) and "network" in body else body
    if not isinstance(payload, dict):
        return None, "network payload must be an object"

    network = normalized_network_config(existing_network)

    if "domain" in payload:
        domain_payload = payload["domain"]
        if domain_payload is None:
            network["domain"]["base"] = None
        elif not isinstance(domain_payload, dict):
            return None, "domain must be an object or null"
        elif "base" in domain_payload:
            domain_value, error = parse_optional_string(domain_payload.get("base"), "domain.base")
            if error:
                return None, error
            if domain_value is not None and not is_valid_domain(domain_value):
                return None, "invalid domain"
            network["domain"]["base"] = domain_value

    if "acme" in payload:
        acme_payload = payload["acme"]
        if acme_payload is None:
            network["acme"]["email"] = None
        elif not isinstance(acme_payload, dict):
            return None, "acme must be an object or null"
        elif "email" in acme_payload:
            email_value, error = parse_optional_string(acme_payload.get("email"), "acme.email")
            if error:
                return None, error
            if email_value is not None and not is_valid_email(email_value):
                return None, "invalid email"
            network["acme"]["email"] = email_value

    if "dns" in payload:
        dns_payload = payload["dns"]
        if dns_payload is None:
            network["dns"]["upstreamServers"] = None
        elif not isinstance(dns_payload, dict):
            return None, "dns must be an object or null"
        elif "upstreamServers" in dns_payload:
            upstream_servers = dns_payload.get("upstreamServers")
            if upstream_servers is None:
                network["dns"]["upstreamServers"] = None
            elif not isinstance(upstream_servers, list):
                return None, "dns.upstreamServers must be a list or null"
            elif len(upstream_servers) > MAX_DNS_UPSTREAM_SERVERS:
                return None, f"dns.upstreamServers must have at most {MAX_DNS_UPSTREAM_SERVERS} entries"
            else:
                cleaned_servers = []
                for value in upstream_servers:
                    item, error = parse_optional_string(value, "dns.upstreamServers[]")
                    if error or item is None or not is_valid_ip_or_host(item):
                        return None, "invalid dns upstream server"
                    cleaned_servers.append(item)
                network["dns"]["upstreamServers"] = cleaned_servers

    if "cloudflare" in payload:
        cloudflare_payload = payload["cloudflare"]
        if cloudflare_payload is None:
            network["cloudflare"] = {
                "zone": None,
                "publicDnsAddress": None,
                "publicProxied": None,
            }
        elif not isinstance(cloudflare_payload, dict):
            return None, "cloudflare must be an object or null"
        else:
            if "zone" in cloudflare_payload:
                zone_value, error = parse_optional_string(cloudflare_payload.get("zone"), "cloudflare.zone")
                if error:
                    return None, error
                if zone_value is not None and not is_valid_domain(zone_value):
                    return None, "invalid cloudflare zone"
                network["cloudflare"]["zone"] = zone_value
            if "publicDnsAddress" in cloudflare_payload:
                address_value, error = parse_optional_string(cloudflare_payload.get("publicDnsAddress"), "cloudflare.publicDnsAddress")
                if error:
                    return None, error
                if address_value is not None and not is_valid_ipv4(address_value):
                    return None, "invalid public dns address"
                network["cloudflare"]["publicDnsAddress"] = address_value
            if "publicProxied" in cloudflare_payload:
                proxied_value = cloudflare_payload.get("publicProxied")
                if proxied_value is not None and not isinstance(proxied_value, bool):
                    return None, "cloudflare.publicProxied must be a boolean or null"
                network["cloudflare"]["publicProxied"] = proxied_value

    if "cloudflared" in payload:
        cloudflared_payload = payload["cloudflared"]
        if cloudflared_payload is None:
            network["cloudflared"] = {
                "enable": None,
                "tunnelName": None,
                "tokenSecretRequest": None,
            }
        elif not isinstance(cloudflared_payload, dict):
            return None, "cloudflared must be an object or null"
        else:
            if "enable" in cloudflared_payload:
                enable_value = cloudflared_payload.get("enable")
                if enable_value is not None and not isinstance(enable_value, bool):
                    return None, "cloudflared.enable must be a boolean or null"
                network["cloudflared"]["enable"] = enable_value
            if "tunnelName" in cloudflared_payload:
                tunnel_name, error = parse_optional_string(cloudflared_payload.get("tunnelName"), "cloudflared.tunnelName")
                if error:
                    return None, error
                network["cloudflared"]["tunnelName"] = tunnel_name
            if "tokenSecretRequest" in cloudflared_payload:
                token_secret_request = cloudflared_payload.get("tokenSecretRequest")
                if token_secret_request is not None and not isinstance(token_secret_request, bool):
                    return None, "cloudflared.tokenSecretRequest must be a boolean or null"
                network["cloudflared"]["tokenSecretRequest"] = token_secret_request

    return network, None


def apply_network_overlay(data, cfg, host_cfg, network_cfg, clear_legacy_domain=False):
    data.setdefault(cfg["hostname"], host_cfg)
    host_entry = data[cfg["hostname"]]
    if clear_legacy_domain:
        host_entry.pop("domain", None)
    compact_network = compact_network_config(network_cfg)
    if compact_network:
        host_entry["network"] = compact_network
    else:
        host_entry.pop("network", None)


def restart_secret_units(cfg, secret_item):
    systemctl_bin = cfg.get("systemctlBin") or "systemctl"
    restart_units = list(dict.fromkeys(secret_item.get("restartUnits") or []))
    restarted_units = []
    skipped_units = []
    errors = []

    for unit in restart_units:
        probe = subprocess.run(
            [systemctl_bin, "show", "--value", "--property", "LoadState", unit],
            text=True,
            capture_output=True,
        )
        load_state = (probe.stdout or "").strip()
        if probe.returncode != 0 or load_state == "not-found":
            skipped_units.append(unit)
            continue
        proc = subprocess.run([systemctl_bin, "restart", unit], text=True, capture_output=True)
        if proc.returncode != 0:
            errors.append({"unit": unit, "stderr": (proc.stderr or "").strip()})
        else:
            restarted_units.append(unit)

    return {
        "ok": len(errors) == 0,
        "restartedUnits": restarted_units,
        "skippedUnits": skipped_units,
        "errors": errors,
    }


def fulfill_secret(cfg, secret_name, secret_value):
    helper = cfg.get("fulfillSecretScript")
    if not helper:
        return {"ok": False, "error": "secret fulfillment not configured", "status": 501}
    if secret_name not in cfg.get("secretInventory", {}):
        return {"ok": False, "error": "unknown secret request", "status": 400}
    if not isinstance(secret_value, str) or secret_value == "":
        return {"ok": False, "error": "secret value must be a non-empty string", "status": 400}

    env = os.environ.copy()
    secret_item = cfg.get("secretInventory", {}).get(secret_name, {})
    if cfg.get("aiSecretsDirectory"):
        env["AI_SECRETS_DIRECTORY"] = cfg["aiSecretsDirectory"]
    if secret_item.get("fileName"):
        env["AI_SECRET_FILE_NAME"] = secret_item["fileName"]
    if secret_item.get("path"):
        env["AI_SECRET_RUNTIME_PATH"] = secret_item["path"]

    proc = subprocess.run([helper, secret_name, "--stdin"], input=secret_value, text=True, capture_output=True, env=env)
    if proc.returncode != 0:
        return {"ok": False, "error": "secret fulfillment failed", "status": 500}

    sync_secret_inventory(cfg)
    restart_result = restart_secret_units(cfg, secret_item)
    if not restart_result["ok"]:
        return {
            "ok": False,
            "error": "secret fulfilled but unit restart failed",
            "status": 500,
            "exists": bool(cfg.get("secretInventory", {}).get(secret_name, {}).get("exists", False)),
            "pendingSecretCount": len(cfg.get("pendingSecrets", [])),
            "restartedUnits": restart_result["restartedUnits"],
            "skippedUnits": restart_result["skippedUnits"],
        }
    return {
        "ok": True,
        "secretName": secret_name,
        "exists": bool(cfg.get("secretInventory", {}).get(secret_name, {}).get("exists", False)),
        "pendingSecretCount": len(cfg.get("pendingSecrets", [])),
        "restartedUnits": restart_result["restartedUnits"],
        "skippedUnits": restart_result["skippedUnits"],
    }


def read_user_managed(cfg):
    expr = f"import {json.dumps(cfg['userManagedFile'])}"
    proc = subprocess.run([cfg["nixBin"], "eval", "--json", "--impure", "--expr", expr], text=True, capture_output=True, check=True)
    return json.loads(proc.stdout)


def nix_render(value, indent=0):
    pad = "  " * indent
    if value is None:
        return "null"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, str):
        return json.dumps(value)
    if isinstance(value, list):
        if not value:
            return "[]"
        inner = "\n".join(f"{'  ' * (indent + 1)}{nix_render(v, indent + 1)}" for v in value)
        return f"[\n{inner}\n{pad}]"
    if isinstance(value, dict):
        if not value:
            return "{}"
        lines = []
        for key in sorted(value.keys()):
            rendered = nix_render(value[key], indent + 1)
            lines.append(f"{'  ' * (indent + 1)}{key} = {rendered};")
        return "{\n" + "\n".join(lines) + f"\n{pad}}}"
    raise TypeError(f"unsupported type: {type(value)!r}")


def write_user_managed(cfg, data):
    path = cfg["userManagedFile"]
    content = nix_render(data) + "\n"
    with open(path, "w", encoding="utf-8") as f:
        f.write(content)


def get_host_user_managed(cfg):
    data = read_user_managed(cfg)
    host_cfg = data.get(cfg["hostname"], {})
    host_cfg.setdefault("ssh", {})
    for user in cfg.get("managedUsers", []):
        host_cfg["ssh"].setdefault(user, {})
        host_cfg["ssh"][user].setdefault("authorizedKeys", [])
    return data, host_cfg


def now_iso8601():
    return datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


def read_extension_request_store(cfg):
    path = cfg.get("extensionRequestStoreFile")
    if not path:
        return {"requests": {}}, None
    if not os.path.exists(path):
        return {"requests": {}}, None
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, json.JSONDecodeError):
        return None, {"ok": False, "error": "extension request store unavailable", "status": 500}
    requests = data.get("requests", {})
    if not isinstance(requests, dict):
        return None, {"ok": False, "error": "extension request store unavailable", "status": 500}
    return {"requests": requests}, None


def write_extension_request_store(cfg, store):
    path = cfg.get("extensionRequestStoreFile")
    parent = os.path.dirname(path)
    if parent:
        os.makedirs(parent, mode=0o700, exist_ok=True)
        os.chmod(parent, 0o700)
    tmp_path = f"{path}.tmp"
    with open(tmp_path, "w", encoding="utf-8") as f:
        json.dump(store, f, indent=2, sort_keys=True)
        f.write("\n")
    os.chmod(tmp_path, 0o600)
    os.replace(tmp_path, path)
    os.chmod(path, 0o600)


def parse_iso8601_utc(value):
    if not isinstance(value, str) or not value:
        return None
    try:
        return datetime.datetime.fromisoformat(value.replace("Z", "+00:00")).astimezone(datetime.timezone.utc)
    except ValueError:
        return None


def compute_extension_request_hash(request):
    payload = json.dumps(request, sort_keys=True, separators=(",", ":")).encode("utf-8")
    return hashlib.sha256(payload).hexdigest()


def extension_approval_is_fresh(cfg, entry):
    approval = entry.get("approval") or {}
    request_hash = entry.get("requestHash")
    approved_at = parse_iso8601_utc(approval.get("approvedAt"))
    ttl_seconds = int(cfg.get("extensionApprovalTtlSeconds", 900) or 900)
    if approval.get("approved") is not True:
        return False
    if not request_hash or approval.get("requestHash") != request_hash:
        return False
    if approved_at is None:
        return False
    age = (datetime.datetime.now(datetime.timezone.utc) - approved_at).total_seconds()
    return age <= ttl_seconds


def extension_deployment_is_active(entry):
    deployment = entry.get("deployment") or {}
    return deployment.get("status") in EXTENSION_ACTIVE_DEPLOYMENT_STATES


def normalize_deployd_status(payload):
    if not isinstance(payload, dict):
        return "unknown", None
    status = payload.get("status")
    deployment_id = payload.get("deploymentId")
    state = payload.get("state")
    if isinstance(state, dict):
        if not isinstance(status, str):
            status = state.get("status")
        if deployment_id is None:
            deployment_id = state.get("deploymentId")
    if not isinstance(status, str):
        status = "unknown"
    return status, deployment_id


def extension_catalog_sources(cfg):
    sources = []
    for source_id, source in sorted((cfg.get("approvedExtensionSources") or {}).items(), key=lambda item: item[0]):
        if not isinstance(source, dict):
            continue
        revisions = [rev for rev in source.get("approvedRevisions", []) if isinstance(rev, str)]
        sources.append(
            {
                "sourceId": source_id,
                "approvedRevisions": revisions,
                "approvedRevisionCount": len(revisions),
            }
        )
    return sources


def extension_catalog_packs(cfg):
    packs = []
    for pack_id, pack in sorted((cfg.get("approvedExtensionPacks") or {}).items(), key=lambda item: item[0]):
        if not isinstance(pack, dict):
            continue
        logical_secrets = []
        for item in pack.get("logicalSecrets", []):
            if not isinstance(item, dict) or not isinstance(item.get("name"), str):
                continue
            logical_secret = {
                "name": item.get("name"),
                "required": bool(item.get("required", False)),
            }
            if isinstance(item.get("description"), str):
                logical_secret["description"] = item.get("description")
            logical_secrets.append(logical_secret)
        publication_defaults = pack.get("publicationDefaults") if isinstance(pack.get("publicationDefaults"), dict) else {}
        safe_publication_defaults = {}
        for key in ["suggestedAccess", "requiresExplicitPublicApproval"]:
            if key in publication_defaults and isinstance(publication_defaults.get(key), (str, bool)):
                safe_publication_defaults[key] = publication_defaults.get(key)
        packs.append(
            {
                "packId": pack_id,
                "packVersion": pack.get("packVersion"),
                "lane": pack.get("lane"),
                "logicalSecrets": logical_secrets,
                "publicationDefaults": safe_publication_defaults,
                "approvedSourceIds": [source_id for source_id in pack.get("approvedSourceIds", []) if isinstance(source_id, str)],
                "allowedTargetHosts": list(cfg.get("extensionRequestTargetHosts", [cfg.get("hostname")]) or []),
                "allowedAccess": ["lan", "lan+vpn"],
            }
        )
    return packs


def extension_request_summary(cfg, entry):
    request = entry.get("request", {})
    validation = entry.get("validation", {})
    approval = entry.get("approval") or {}
    deployment = entry.get("deployment") or {}
    return {
        "requestId": request.get("requestId"),
        "instanceId": request.get("instanceId"),
        "targetHost": request.get("targetHost"),
        "sourceId": request.get("sourceId"),
        "revision": request.get("revision"),
        "packId": request.get("packId"),
        "mode": request.get("mode"),
        "enabled": request.get("enabled"),
        "state": entry.get("state"),
        "validationOk": bool(validation.get("ok", False)),
        "requestHash": entry.get("requestHash"),
        "approvalApproved": bool(approval.get("approved", False)),
        "approvalFresh": extension_approval_is_fresh(cfg, entry),
        "approvalApprovedAt": approval.get("approvedAt"),
        "deploymentStatus": deployment.get("status"),
        "deploymentId": deployment.get("deploymentId"),
        "createdAt": entry.get("createdAt"),
        "updatedAt": entry.get("updatedAt"),
    }


def normalize_request_key_name(name):
    if not isinstance(name, str):
        return ""
    return re.sub(r"[^a-z0-9]", "", name.lower())


def find_disallowed_request_key(value, path="", allowed_key_paths=None):
    allowed_key_paths = allowed_key_paths or set()
    if isinstance(value, dict):
        for key, child in value.items():
            child_path = f"{path}.{key}" if path else str(key)
            normalized = normalize_request_key_name(key)
            if child_path not in allowed_key_paths and any(part in normalized for part in DISALLOWED_REQUEST_KEY_PARTS):
                return child_path
            nested = find_disallowed_request_key(child, child_path, allowed_key_paths)
            if nested:
                return nested
    elif isinstance(value, list):
        for index, child in enumerate(value):
            nested = find_disallowed_request_key(child, f"{path}[{index}]" if path else f"[{index}]", allowed_key_paths)
            if nested:
                return nested
    return None


def find_disallowed_request_value(value, path=""):
    if isinstance(value, str):
        if RUN_SECRETS_RE.search(value):
            return path or "value", "runtime secret path"
        if AUTHORIZATION_RE.search(value):
            return path or "value", "authorization header"
        if BEARER_RE.search(value):
            return path or "value", "bearer token"
        if TOKEN_VALUE_RE.search(value):
            return path or "value", "token-like value"
        if DSN_RE.search(value):
            return path or "value", "dsn-like value"
    elif isinstance(value, dict):
        for key, child in value.items():
            child_path = f"{path}.{key}" if path else str(key)
            found_path, reason = find_disallowed_request_value(child, child_path)
            if found_path:
                return found_path, reason
    elif isinstance(value, list):
        for index, child in enumerate(value):
            found_path, reason = find_disallowed_request_value(child, f"{path}[{index}]" if path else f"[{index}]")
            if found_path:
                return found_path, reason
    return None, None


def validate_json_payload_against_schema(schema_path, payload, label):
    if Draft202012Validator is None:
        return f"{label} schema validator unavailable"
    try:
        with open(schema_path, "r", encoding="utf-8") as f:
            schema = json.load(f)
    except (OSError, json.JSONDecodeError):
        return f"{label} schema unavailable"
    validator = Draft202012Validator(schema, format_checker=FormatChecker())
    errors = sorted(validator.iter_errors(payload), key=lambda e: list(e.path))
    if not errors:
        return None
    path = ".".join(str(part) for part in errors[0].path) or "<root>"
    return f"{label} failed schema validation at {path}"


def validate_generic_web_flake_app_request(cfg, body):
    settings = body.get("settings")
    if not isinstance(settings, dict):
        return "settings must be an object"
    schema_path = cfg.get("genericWebFlakeAppSettingsSchema")
    if schema_path:
        schema_error = validate_json_payload_against_schema(schema_path, settings, "generic-web-flake-app settings")
        if schema_error:
            return schema_error
    flake = settings.get("flake") if isinstance(settings.get("flake"), dict) else {}
    if flake.get("sourceId") != body.get("sourceId"):
        return "generic-web-flake-app settings flake.sourceId must match request sourceId"
    if flake.get("revision") != body.get("revision"):
        return "generic-web-flake-app settings flake.revision must match request revision"
    return None


def validate_extension_request(cfg, body):
    if not isinstance(body, dict):
        return None, {"ok": False, "error": "request body must be an object"}

    encoded_body = json.dumps(body, sort_keys=True).encode("utf-8")
    if len(encoded_body) > MAX_EXTENSION_REQUEST_BYTES:
        return None, {"ok": False, "error": "extension request too large"}

    unknown_fields = sorted(set(body.keys()) - ALLOWED_EXTENSION_REQUEST_FIELDS)
    if unknown_fields:
        return None, {"ok": False, "error": f"unsupported field: {unknown_fields[0]}"}

    required_fields = [
        "apiVersion",
        "kind",
        "requestId",
        "mode",
        "enabled",
        "targetHost",
        "sourceId",
        "revision",
        "packId",
        "settings",
    ]
    missing_fields = [field for field in required_fields if field not in body]
    if missing_fields:
        return None, {"ok": False, "error": f"missing required field: {missing_fields[0]}"}

    if body.get("apiVersion") != "homelab.extensionRequest/v1alpha1":
        return None, {"ok": False, "error": "invalid apiVersion"}
    if body.get("kind") != "ExtensionInstanceRequest":
        return None, {"ok": False, "error": "invalid kind"}

    for field in ["requestId", "targetHost", "sourceId", "packId", "instanceId"]:
        value = body.get(field)
        if not isinstance(value, str) or not IDENTIFIER_RE.fullmatch(value):
            return None, {"ok": False, "error": f"invalid {field}"}

    revision = body.get("revision")
    if not isinstance(revision, str) or not REVISION_RE.fullmatch(revision):
        return None, {"ok": False, "error": "invalid revision"}

    if not isinstance(body.get("enabled"), bool):
        return None, {"ok": False, "error": "enabled must be a boolean"}

    if body.get("mode") not in {"canary", "primary"}:
        return None, {"ok": False, "error": "invalid mode"}
    if body.get("mode") != "canary":
        return None, {"ok": False, "error": "only canary mode is allowed in phase1"}

    target_hosts = cfg.get("extensionRequestTargetHosts", [cfg.get("hostname")])
    if body.get("targetHost") not in target_hosts:
        return None, {"ok": False, "error": "target host not allowed"}

    if not isinstance(body.get("settings"), dict):
        return None, {"ok": False, "error": "settings must be an object"}
    allowed_settings_key_paths = {"settings.logicalSecrets"} if body.get("packId") == "generic-web-flake-app" else set()
    disallowed_settings_key = find_disallowed_request_key(body.get("settings"), "settings", allowed_settings_key_paths)
    if disallowed_settings_key:
        return None, {"ok": False, "error": f"secret-like field is not allowed in settings: {disallowed_settings_key}"}
    disallowed_settings_value, disallowed_settings_reason = find_disallowed_request_value(body.get("settings"), "settings")
    if disallowed_settings_value:
        return None, {"ok": False, "error": f"secret-like value is not allowed in settings: {disallowed_settings_value} ({disallowed_settings_reason})"}

    logical_secrets = body.get("logicalSecrets", {})
    if logical_secrets is None:
        logical_secrets = {}
    if not isinstance(logical_secrets, dict):
        return None, {"ok": False, "error": "logicalSecrets must be an object"}
    for key, value in logical_secrets.items():
        if not isinstance(key, str) or not LOGICAL_SECRET_RE.fullmatch(key):
            return None, {"ok": False, "error": f"invalid logical secret name: {key}"}
        if not isinstance(value, str) or not LOGICAL_SECRET_RE.fullmatch(value):
            return None, {"ok": False, "error": f"invalid logical secret binding: {key}"}
    disallowed_secret_value, disallowed_secret_reason = find_disallowed_request_value(logical_secrets, "logicalSecrets")
    if disallowed_secret_value:
        return None, {"ok": False, "error": f"secret-like value is not allowed in logicalSecrets: {disallowed_secret_value} ({disallowed_secret_reason})"}

    publish = body.get("publish")
    if publish is not None:
        if not isinstance(publish, dict):
            return None, {"ok": False, "error": "publish must be an object"}
        unknown_publish = sorted(set(publish.keys()) - {"host", "access"})
        if unknown_publish:
            return None, {"ok": False, "error": f"unsupported publish field: {unknown_publish[0]}"}
        host = publish.get("host")
        access = publish.get("access")
        if not isinstance(host, str) or not is_valid_domain(host.strip()):
            return None, {"ok": False, "error": "invalid publish host"}
        if access not in {"lan", "lan+vpn", "public"}:
            return None, {"ok": False, "error": "invalid publish access"}
        if access == "public":
            return None, {"ok": False, "error": "public access is not allowed in phase1"}

    operator_policy = body.get("operatorPolicy")
    if operator_policy is not None:
        if not isinstance(operator_policy, dict):
            return None, {"ok": False, "error": "operatorPolicy must be an object"}
        unknown_policy = sorted(set(operator_policy.keys()) - {"allowPublicExposure", "backupProfile"})
        if unknown_policy:
            return None, {"ok": False, "error": f"unsupported operatorPolicy field: {unknown_policy[0]}"}
        if "allowPublicExposure" in operator_policy and not isinstance(operator_policy.get("allowPublicExposure"), bool):
            return None, {"ok": False, "error": "allowPublicExposure must be a boolean"}
        if "backupProfile" in operator_policy and (not isinstance(operator_policy.get("backupProfile"), str) or not operator_policy.get("backupProfile").strip()):
            return None, {"ok": False, "error": "backupProfile must be a non-empty string"}
        disallowed_policy_key = find_disallowed_request_key(operator_policy, "operatorPolicy")
        if disallowed_policy_key:
            return None, {"ok": False, "error": f"secret-like field is not allowed in operatorPolicy: {disallowed_policy_key}"}
        disallowed_policy_value, disallowed_policy_reason = find_disallowed_request_value(operator_policy, "operatorPolicy")
        if disallowed_policy_value:
            return None, {"ok": False, "error": f"secret-like value is not allowed in operatorPolicy: {disallowed_policy_value} ({disallowed_policy_reason})"}

    source = (cfg.get("approvedExtensionSources") or {}).get(body.get("sourceId"))
    if not isinstance(source, dict):
        return None, {"ok": False, "error": "sourceId is not approved"}
    if revision not in source.get("approvedRevisions", []):
        return None, {"ok": False, "error": "revision is not approved for sourceId"}

    pack = (cfg.get("approvedExtensionPacks") or {}).get(body.get("packId"))
    if not isinstance(pack, dict):
        return None, {"ok": False, "error": "packId is not approved"}
    if body.get("sourceId") not in pack.get("approvedSourceIds", []):
        return None, {"ok": False, "error": "sourceId is not approved for packId"}
    if body.get("packId") == "generic-web-flake-app":
        generic_web_error = validate_generic_web_flake_app_request(cfg, body)
        if generic_web_error:
            return None, {"ok": False, "error": generic_web_error}

    required_logical_secrets = [
        item.get("name")
        for item in pack.get("logicalSecrets", [])
        if isinstance(item, dict) and item.get("required") is True and isinstance(item.get("name"), str)
    ]
    missing_logical_secrets = [name for name in required_logical_secrets if name not in logical_secrets]
    if missing_logical_secrets:
        return None, {"ok": False, "error": "missing required logical secrets", "missingLogicalSecrets": missing_logical_secrets}

    normalized = {
        "apiVersion": "homelab.extensionRequest/v1alpha1",
        "kind": "ExtensionInstanceRequest",
        "requestId": body["requestId"],
        "mode": body["mode"],
        "enabled": body["enabled"],
        "targetHost": body["targetHost"],
        "sourceId": body["sourceId"],
        "revision": revision,
        "packId": body["packId"],
        "instanceId": body["instanceId"],
        "settings": body["settings"],
    }
    if logical_secrets:
        normalized["logicalSecrets"] = logical_secrets
    if publish is not None:
        normalized["publish"] = {"host": publish["host"].strip(), "access": publish["access"]}
    if operator_policy is not None:
        normalized["operatorPolicy"] = operator_policy

    validation = {
        "ok": True,
        "targetHostAllowed": True,
        "sourceApproved": True,
        "revisionApproved": True,
        "packApproved": True,
        "sourcePackLinked": True,
        "requiredLogicalSecrets": required_logical_secrets,
        "missingLogicalSecrets": [],
        "publicAccessAllowed": False,
    }
    return normalized, validation


def upsert_extension_request(cfg, body, actor):
    store, error = read_extension_request_store(cfg)
    if error:
        return None, error
    normalized, validation = validate_extension_request(cfg, body)
    if validation.get("ok") is not True:
        return None, {**validation, "status": 400}
    request_id = normalized["requestId"]
    now = now_iso8601()
    existing = store["requests"].get(request_id, {})
    if existing and extension_deployment_is_active(existing):
        return None, {"ok": False, "error": "cannot update request with active deployment", "status": 409}
    created_at = existing.get("createdAt", now)
    audit = list(existing.get("audit", []))
    previous_hash = existing.get("requestHash")
    request_hash = compute_extension_request_hash(normalized)
    approval = existing.get("approval") if isinstance(existing.get("approval"), dict) else None
    deployment = existing.get("deployment") if isinstance(existing.get("deployment"), dict) else None
    if previous_hash and previous_hash != request_hash:
        approval = {
            "approved": False,
            "requestHash": request_hash,
            "invalidatedAt": now,
            "invalidatedReason": "request-updated",
        }
        deployment = None
        audit.append({"at": now, "action": "approval-invalidated", "actor": actor, "reason": "request-updated"})
    audit.append({"at": now, "action": "updated" if existing else "created", "actor": actor})
    entry = {
        "request": normalized,
        "requestHash": request_hash,
        "validation": validation,
        "state": "validated",
        "createdAt": created_at,
        "updatedAt": now,
        "audit": audit,
        "approval": approval,
        "deployment": deployment,
    }
    store["requests"][request_id] = entry
    try:
        write_extension_request_store(cfg, store)
    except OSError:
        return None, {"ok": False, "error": "failed to persist extension request", "status": 500}
    return entry, None


def revalidate_extension_request(cfg, request_id, actor):
    store, error = read_extension_request_store(cfg)
    if error:
        return None, error
    entry = store["requests"].get(request_id)
    if not isinstance(entry, dict):
        return None, {"ok": False, "error": "extension request not found", "status": 404}
    normalized, validation = validate_extension_request(cfg, entry.get("request", {}))
    if validation.get("ok") is not True:
        return None, {**validation, "status": 400}
    now = now_iso8601()
    audit = list(entry.get("audit", []))
    audit.append({"at": now, "action": "validated", "actor": actor})
    request_hash = compute_extension_request_hash(normalized)
    updated = {
        "request": normalized,
        "requestHash": request_hash,
        "validation": validation,
        "state": "validated",
        "createdAt": entry.get("createdAt", now),
        "updatedAt": now,
        "audit": audit,
        "approval": entry.get("approval"),
        "deployment": entry.get("deployment"),
    }
    store["requests"][request_id] = updated
    try:
        write_extension_request_store(cfg, store)
    except OSError:
        return None, {"ok": False, "error": "failed to persist extension request", "status": 500}
    return updated, None


def approve_extension_request(cfg, request_id, actor):
    store, error = read_extension_request_store(cfg)
    if error:
        return None, error
    entry = store["requests"].get(request_id)
    if not isinstance(entry, dict):
        return None, {"ok": False, "error": "extension request not found", "status": 404}
    if not entry.get("validation", {}).get("ok", False):
        return None, {"ok": False, "error": "extension request is not validated", "status": 409}
    now = now_iso8601()
    approval = {
        "approved": True,
        "requestHash": entry.get("requestHash"),
        "approvedAt": now,
        "approvedBy": actor,
    }
    updated = {
        **entry,
        "approval": approval,
        "updatedAt": now,
        "audit": list(entry.get("audit", [])) + [{"at": now, "action": "approved", "actor": actor, "requestHash": entry.get("requestHash")}],
    }
    store["requests"][request_id] = updated
    try:
        write_extension_request_store(cfg, store)
    except OSError:
        return None, {"ok": False, "error": "failed to persist extension request", "status": 500}
    return updated, None


def sanitize_extension_deploy_result(cfg, entry, message=None):
    deployment = entry.get("deployment") or {}
    payload = {
        "ok": True,
        "requestId": entry.get("request", {}).get("requestId"),
        "requestHash": entry.get("requestHash"),
        "approvalFresh": extension_approval_is_fresh(cfg, entry),
        "deployment": {
            "status": deployment.get("status"),
            "deploymentId": deployment.get("deploymentId"),
        },
    }
    if message:
        payload["message"] = message
    return payload


def parse_active_extension_deployment(payload):
    status, deployment_id = normalize_deployd_status(payload)
    if status not in EXTENSION_ACTIVE_DEPLOYMENT_STATES:
        return None
    if not isinstance(deployment_id, str):
        return None
    deployment_id = deployment_id.strip()
    if not deployment_id:
        return None
    return {
        "status": status,
        "deploymentId": deployment_id,
    }


def deployd_has_active_candidate(cfg):
    payload = request_deployd(cfg["deploydBin"], "status")
    status, deployment_id = normalize_deployd_status(payload)
    if status in EXTENSION_ACTIVE_DEPLOYMENT_STATES:
        return True
    if isinstance(payload, dict) and payload.get("ok") is False:
        return None
    return False


def request_extension_deploy(cfg, request_id, actor):
    store, error = read_extension_request_store(cfg)
    if error:
        return None, error
    entry = store["requests"].get(request_id)
    if not isinstance(entry, dict):
        return None, {"ok": False, "error": "extension request not found", "status": 404}
    request = entry.get("request") or {}
    if entry.get("state") != "validated" or not entry.get("validation", {}).get("ok", False):
        return None, {"ok": False, "error": "extension request is not validated", "status": 409}
    if request.get("mode") != "canary":
        return None, {"ok": False, "error": "only canary mode is deployable in this slice", "status": 409}
    if request.get("targetHost") not in cfg.get("extensionRequestTargetHosts", [cfg.get("hostname")]):
        return None, {"ok": False, "error": "target host not allowed", "status": 409}
    if not extension_approval_is_fresh(cfg, entry):
        return None, {"ok": False, "error": "extension request approval is missing or stale", "status": 409}
    if extension_deployment_is_active(entry):
        return None, {"ok": False, "error": "extension request already has an active deployment", "status": 409}
    global_active = deployd_has_active_candidate(cfg)
    if global_active is None:
        return None, {"ok": False, "error": "deployd status unavailable", "status": 409}
    if global_active is True:
        return None, {"ok": False, "error": "another deployment is already active", "status": 409}

    params = {
        "flake": cfg.get("defaultFlake"),
        "host": request.get("targetHost"),
        "timeout": cfg.get("confirmationTimeout"),
        "healthProfiles": cfg.get("healthProfiles", []),
    }
    deploy_result = request_deployd(cfg["deploydBin"], "deploy", params)
    if not isinstance(deploy_result, dict) or deploy_result.get("ok") is not True:
        return None, {"ok": False, "error": "extension deploy request failed", "status": 502}

    active_deployment = parse_active_extension_deployment(deploy_result)
    if active_deployment is None:
        return None, {"ok": False, "error": "extension deploy request failed", "status": 502}

    now = now_iso8601()
    deployment = {
        "status": active_deployment["status"],
        "deploymentId": active_deployment["deploymentId"],
        "requestedAt": now,
    }
    updated = {
        **entry,
        "updatedAt": now,
        "deployment": deployment,
        "audit": list(entry.get("audit", [])) + [{"at": now, "action": "deploy-requested", "actor": actor, "deploymentId": deployment.get("deploymentId"), "status": deployment.get("status")}],
    }
    store["requests"][request_id] = updated
    try:
        write_extension_request_store(cfg, store)
    except OSError:
        return None, {"ok": False, "error": "failed to persist extension request", "status": 500}
    return sanitize_extension_deploy_result(cfg, updated, "extension deploy requested"), None


def sanitize_extension_rollback_reason(reason):
    if reason is None:
        return "extension-request"
    if not isinstance(reason, str):
        return None
    value = reason.strip()
    if not value or len(value) > MAX_EXTENSION_ROLLBACK_REASON_LENGTH or any(ord(ch) < 32 for ch in value):
        return None
    return value


def update_extension_request_deployment_action(cfg, request_id, actor, action, reason=None):
    store, error = read_extension_request_store(cfg)
    if error:
        return None, error
    entry = store["requests"].get(request_id)
    if not isinstance(entry, dict):
        return None, {"ok": False, "error": "extension request not found", "status": 404}
    deployment = entry.get("deployment") or {}
    if not extension_deployment_is_active(entry) or not deployment.get("deploymentId"):
        return None, {"ok": False, "error": "extension request has no active deployment", "status": 409}

    params = {"deploymentId": deployment.get("deploymentId")}
    if action == "rollback":
        safe_reason = sanitize_extension_rollback_reason(reason)
        if safe_reason is None:
            return None, {"ok": False, "error": "invalid rollback reason", "status": 400}
        params["reason"] = safe_reason

    deploy_result = request_deployd(cfg["deploydBin"], action, params)
    if not isinstance(deploy_result, dict) or deploy_result.get("ok") is not True:
        return None, {"ok": False, "error": f"extension {action} request failed", "status": 502}

    now = now_iso8601()
    new_status = "confirmed" if action == "confirm" else "rolled_back"
    updated_deployment = {
        **deployment,
        "status": new_status,
    }
    if action == "confirm":
        updated_deployment["confirmedAt"] = now
    else:
        updated_deployment["rolledBackAt"] = now
    updated = {
        **entry,
        "updatedAt": now,
        "deployment": updated_deployment,
        "audit": list(entry.get("audit", [])) + [{"at": now, "action": action, "actor": actor, "deploymentId": deployment.get("deploymentId")}],
    }
    store["requests"][request_id] = updated
    try:
        write_extension_request_store(cfg, store)
    except OSError:
        return None, {"ok": False, "error": "failed to persist extension request", "status": 500}
    message = "extension deployment confirmed" if action == "confirm" else "extension deployment rolled back"
    return sanitize_extension_deploy_result(cfg, updated, message), None


def dashboard_html(cfg):
    return f"""<!doctype html>
<html lang=\"en\">
<head>
  <meta charset=\"utf-8\" />
  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1\" />
  <title>Homelab \xb7 {html.escape(cfg['hostname'])}</title>
  <link href="https://fonts.googleapis.com/css2?family=Bricolage+Grotesque:opsz,wght@12..96,400;12..96,600;12..96,700;12..96,800&family=DM+Mono:ital,wght@0,300;0,400;0,500;1,400&display=swap" rel="stylesheet" />
  <style>
    *, *::before, *::after {{ box-sizing: border-box; margin: 0; padding: 0; }}
    :root {{
      --forest:    #1A3C2B;
      --mid:       #2D6A4F;
      --vivid:     #40916C;
      --bright:    #52B788;
      --soft:      #95D5B2;
      --pale:      #D8F3DC;
      --lime:      #B7E04B;
      --lime-dk:   #8AAE18;
      --lime-lt:   #D4F55A;
      --cream:     #F7F4EE;
      --mist:      #EBF5EE;
      --ink:       #0A180F;
      --amber:     #D98916;
      --red:       #C2413B;
      --purple:    #7C6DF2;
      --radius:    20px;
      --radius-sm: 12px;
      --mono:      'DM Mono', monospace;
      --display:   'Bricolage Grotesque', sans-serif;
      --sidebar:   260px;
      --shadow:    0 18px 46px rgba(10, 24, 15, 0.12);
      --ease:      cubic-bezier(.22,1,.36,1);
    }}

    html {{ height: 100%; background: var(--cream); }}
    body {{
      min-height: 100%;
      background: var(--cream);
      color: var(--ink);
      font-family: var(--display);
      font-size: 15px;
      line-height: 1.62;
      overflow: hidden;
    }}
    body::before {{
      content:''; position: fixed; inset: 0; pointer-events: none; z-index: 20;
      background-image: url("data:image/svg+xml,%3Csvg viewBox='0 0 200 200' xmlns='http://www.w3.org/2000/svg'%3E%3Cfilter id='n'%3E%3CfeTurbulence type='fractalNoise' baseFrequency='0.85' numOctaves='4' stitchTiles='stitch'/%3E%3C/filter%3E%3Crect width='100%25' height='100%25' filter='url(%23n)' opacity='0.035'/%3E%3C/svg%3E");
      opacity: .42;
    }}

    /* ── Shell ── */
    .shell {{ display: flex; height: 100vh; }}

    /* ── Sidebar ── */
    .sidebar {{
      width: var(--sidebar); min-width: var(--sidebar);
      background: var(--forest); color: var(--pale);
      border-right: 1px solid rgba(149,213,178,.14);
      display: flex; flex-direction: column;
      position: relative; overflow: hidden;
    }}
    .sidebar::before {{
      content:''; position:absolute; width: 360px; height: 360px; left: -180px; top: -110px;
      background: radial-gradient(circle, rgba(183,224,75,.14), transparent 66%);
      pointer-events:none;
    }}
    .logo {{ position: relative; z-index: 1; padding: 28px 24px 24px; border-bottom: 1px solid rgba(149,213,178,.12); }}
    .logo-name {{
      font-family: var(--display); font-size: 25px; font-weight: 800;
      letter-spacing: -1px; text-transform: lowercase; color: var(--cream);
      line-height: 1;
    }}
    .logo-name::after {{ content: '.'; color: var(--lime); }}
    .logo-sub  {{
      font-family: var(--mono); font-size: 10px; letter-spacing: .22em;
      color: var(--soft); text-transform: uppercase; margin-top: 8px;
    }}
    .nav {{ position: relative; z-index: 1; flex: 1; padding: 14px 10px; }}
    .nav-item {{
      display: flex; align-items: center; gap: 10px;
      padding: 12px 14px; margin: 2px 0; cursor: pointer;
      color: rgba(216,243,220,.68); font-family: var(--mono); font-size: 11px;
      letter-spacing: .12em; text-transform: uppercase;
      border: 1px solid transparent; border-radius: 999px;
      transition: color .15s, background .15s, border-color .15s, transform .15s;
      user-select: none;
    }}
    .nav-item:hover {{ color: var(--cream); background: rgba(255,255,255,.045); transform: translateX(1px); }}
    .nav-item.active {{ color: var(--ink); border-color: rgba(183,224,75,.55); background: var(--lime); }}
    .nav-icon {{ width: 16px; text-align: center; flex-shrink: 0; font-size: 12px; }}
    .nav-badge {{
      font-size: 10px; background: rgba(217,137,22,.16); color: var(--lime-lt);
      border: 1px solid rgba(183,224,75,.22); border-radius: 999px; padding: 1px 7px; margin-left: auto;
    }}
    .sidebar-foot {{
      position: relative; z-index: 1; padding: 16px 24px; border-top: 1px solid rgba(149,213,178,.12);
      font-family: var(--mono); font-size: 10px; letter-spacing: .14em; color: rgba(149,213,178,.55);
    }}
    .sidebar-foot span {{ color: var(--soft); }}

    /* ── Main ── */
    .main {{ flex: 1; display: flex; flex-direction: column; overflow: hidden; }}
    .topbar {{
      height: 72px; border-bottom: 1px solid rgba(216,243,220,.9);
      display: flex; align-items: center; padding: 0 36px; flex-shrink: 0;
      background: rgba(247,244,238,.86); backdrop-filter: blur(18px); -webkit-backdrop-filter: blur(18px);
    }}
    .topbar-label {{ font-family: var(--mono); font-size: 11px; letter-spacing: .18em; text-transform: uppercase; color: var(--vivid); }}
    .topbar-label span {{ color: var(--forest); }}
    .content {{ flex: 1; overflow-y: auto; padding: 34px 36px 48px; }}

    /* ── Sections ── */
    .section {{ display: none; max-width: 1120px; }}
    .section.active {{ display: block; animation: riseUp .45s var(--ease) both; }}
    @keyframes riseUp {{ from {{ opacity: 0; transform: translateY(14px); }} to {{ opacity: 1; transform: none; }} }}

    /* ── Cards ── */
    .card {{
      background: rgba(255,255,255,.34); border: 1px solid var(--pale);
      border-radius: 28px; padding: 24px 26px; margin-bottom: 18px;
      box-shadow: 0 1px 0 rgba(255,255,255,.42) inset;
    }}
    .card-title {{
      font-family: var(--mono); font-size: 10px; letter-spacing: .24em; text-transform: uppercase;
      color: var(--vivid); margin-bottom: 18px; display: flex; align-items: center; gap: 12px;
    }}
    .card-title::before {{ content:''; width: 18px; height: 1px; background: var(--lime); }}

    /* ── Stat grid ── */
    .stat-grid {{ display: grid; grid-template-columns: repeat(auto-fill, minmax(165px, 1fr)); gap: 14px; margin-bottom: 18px; }}
    .stat-card {{
      background: var(--forest); border: 1px solid rgba(149,213,178,.12);
      border-radius: 22px; padding: 18px 18px; position: relative; overflow: hidden;
    }}
    .stat-card::after {{ content:''; position:absolute; right:-50px; top:-60px; width:120px; height:120px; border-radius:50%; background:rgba(183,224,75,.08); }}
    .stat-label {{ font-family: var(--mono); font-size: 10px; letter-spacing: .16em; text-transform: uppercase; color: rgba(149,213,178,.62); margin-bottom: 8px; }}
    .stat-value {{ font-size: 24px; font-weight: 800; letter-spacing: -.8px; color: var(--cream); }}

    /* ── Pills ── */
    .pill {{ display: inline-flex; align-items: center; gap: 5px; font-family: var(--mono); font-size: 10px; padding: 5px 10px; border-radius: 999px; font-weight: 500; letter-spacing: .08em; text-transform: uppercase; border: 1px solid; }}
    .pill-green  {{ background: rgba(183,224,75,.12); color: var(--lime-lt); border-color: rgba(183,224,75,.32); }}
    .pill-amber  {{ background: rgba(217,137,22,.11); color: #E6A437; border-color: rgba(217,137,22,.28); }}

    /* ── KV table (status detail) ── */
    .kv-table {{ width: 100%; border-collapse: collapse; }}
    .kv-table td {{ padding: 11px 4px; border-bottom: 1px solid var(--pale); vertical-align: top; font-size: 14px; }}
    .kv-table tr:last-child td {{ border-bottom: none; }}
    .kv-key {{ color: var(--mid); width: 190px; font-family: var(--mono); font-size: 11px; letter-spacing: .08em; text-transform: uppercase; }}
    .kv-val {{ color: var(--forest); font-weight: 700; }}

    /* ── Inputs ── */
    .field {{ margin-top: 14px; }}
    .field label {{ display: block; font-family: var(--mono); font-size: 11px; letter-spacing: .1em; text-transform: uppercase; color: var(--mid); margin-bottom: 7px; }}
    .field label .hint {{ color: var(--soft); font-size: 10px; margin-left: 6px; text-transform: none; letter-spacing: .04em; }}
    .field input, .field textarea, .field select {{
      width: 100%; background: rgba(235,245,238,.68); border: 1px solid var(--pale);
      border-radius: 12px; color: var(--ink); font-family: var(--mono); font-size: 13px;
      padding: 11px 13px; outline: none;
      transition: border-color .15s, box-shadow .15s, background .15s;
    }}
    .field input:focus, .field textarea:focus, .field select:focus {{
      border-color: var(--lime-dk); box-shadow: 0 0 0 3px rgba(183,224,75,.18); background: rgba(255,255,255,.72);
    }}
    .field input:disabled, .field textarea:disabled {{ opacity: .48; cursor: not-allowed; }}
    .field select option {{ background: var(--cream); }}

    /* ── Fieldsets ── */
    fieldset {{ border: 1px solid var(--pale); border-radius: 20px; padding: 18px 18px 20px; margin-top: 14px; background: rgba(235,245,238,.36); }}
    legend {{ padding: 0 8px; font-family: var(--mono); font-size: 10px; letter-spacing: .18em; text-transform: uppercase; color: var(--vivid); }}
    .reserved-fs {{ opacity: .72; }}
    .reserved-fs legend {{ display: flex; align-items: center; gap: 8px; }}
    .badge-reserved {{ font-size: 9px; letter-spacing: .1em; text-transform: uppercase; background: var(--pale); color: var(--mid); border-radius: 999px; padding: 2px 8px; }}

    /* ── Deploy notice ── */
    .deploy-notice {{
      background: rgba(183,224,75,.10); border: 1px solid rgba(183,224,75,.28);
      border-radius: 18px; padding: 13px 16px;
      font-size: 14px; color: var(--forest); margin-bottom: 18px; line-height: 1.55;
    }}

    /* ── Buttons ── */
    .btn {{
      display: inline-flex; align-items: center; justify-content: center; gap: 8px;
      min-height: 42px; padding: 10px 18px; border-radius: 999px; font-family: var(--mono);
      font-size: 11px; font-weight: 500; letter-spacing: .14em; text-transform: uppercase;
      cursor: pointer; border: 1px solid transparent; transition: background .15s, color .15s, border-color .15s, transform .15s;
      background: transparent; color: var(--mid);
    }}
    .btn:hover {{ transform: translateY(-1px); }}
    .btn-primary {{ background: var(--lime); border-color: var(--lime); color: var(--ink); }}
    .btn-primary:hover {{ background: var(--lime-dk); border-color: var(--lime-dk); color: var(--cream); }}
    .btn-amber {{ background: rgba(217,137,22,.12); border-color: rgba(217,137,22,.32); color: var(--amber); }}
    .btn-amber:hover {{ background: rgba(217,137,22,.18); }}
    .btn:disabled {{ opacity: .42; cursor: not-allowed; pointer-events: none; transform: none; }}
    .save-row {{ display: flex; align-items: center; gap: 12px; margin-top: 18px; flex-wrap: wrap; }}
    .save-ok  {{ font-size: 13px; color: var(--lime-dk); }}
    .save-err {{ font-size: 13px; color: var(--red); }}

    /* ── Item lists (services / secrets) ── */
    .group-hdr {{ font-family: var(--mono); font-size: 10px; letter-spacing: .16em; text-transform: uppercase; color: var(--vivid); margin: 20px 0 10px; }}
    .group-hdr:first-child {{ margin-top: 0; }}
    .summary-row {{ display: flex; flex-wrap: wrap; gap: 8px; margin-bottom: 16px; }}
    .item-list {{ list-style: none; padding: 0; display: grid; gap: 10px; }}
    .item {{ border: 1px solid var(--pale); border-radius: 18px; padding: 15px 16px; background: rgba(235,245,238,.48); }}
    .item + .item {{ margin-top: 0; }}
    .item-host     {{ font-size: 17px; font-weight: 800; letter-spacing: -.4px; color: var(--forest); margin-bottom: 4px; }}
    .item-upstream {{ font-family: var(--mono); font-size: 11px; color: var(--mid); margin-bottom: 9px; }}
    .item-desc     {{ font-size: 13px; color: var(--mid); margin-bottom: 9px; }}
    .item-meta     {{ display: flex; flex-wrap: wrap; gap: 7px; }}
    .chip {{ display:inline-flex; align-items:center; font-family: var(--mono); font-size: 10px; letter-spacing: .08em; text-transform: uppercase; padding: 4px 9px; border-radius: 999px; border: 1px solid var(--pale); color: var(--mid); background: rgba(255,255,255,.32); }}
    .chip-pending {{ background: rgba(217,137,22,.10); border-color: rgba(217,137,22,.24); color: var(--amber); }}
    .chip-present {{ background: rgba(183,224,75,.13); border-color: rgba(138,174,24,.25); color: var(--lime-dk); }}
    .chip-pub     {{ border-color: rgba(217,137,22,.32);  color: var(--amber); }}
    .chip-vpn     {{ border-color: rgba(124,109,242,.28); color: var(--purple); }}
    .chip-lan     {{ border-color: rgba(82,183,136,.32);  color: var(--vivid); }}

    /* ── SSH key items ── */
    .key-item {{ padding: 12px 0; border-bottom: 1px solid var(--pale); }}
    .key-item:last-child {{ border-bottom: none; }}
    .key-type    {{ font-family: var(--mono); font-size: 10px; color: var(--lime-dk); letter-spacing: .12em; text-transform: uppercase; }}
    .key-fp      {{ font-family: var(--mono); font-size: 12px; color: var(--mid); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; max-width: 100%; }}
    .key-comment {{ font-size: 12px; color: var(--soft); margin-top: 1px; }}

    /* ── Write-only notice ── */
    .write-only-notice {{
      font-size: 13px; color: var(--forest);
      background: rgba(194,65,59,.06); border: 1px solid rgba(194,65,59,.14);
      border-radius: 16px; padding: 11px 13px; margin-bottom: 16px;
    }}

    /* ── Pre ── */
    pre {{ white-space: pre-wrap; overflow-wrap: anywhere; background: var(--forest); border: 1px solid rgba(149,213,178,.14); padding: 13px 14px; border-radius: 16px; font-family: var(--mono); font-size: 12px; color: var(--soft); margin-top: 12px; }}
    .hidden {{ display: none; }}
    code {{ color: var(--red); font-family: var(--mono); }}
    a:focus-visible, button:focus-visible, input:focus-visible, textarea:focus-visible, select:focus-visible, .nav-item:focus-visible {{ outline: 3px solid var(--lime); outline-offset: 3px; }}

    /* ── Scrollbar ── */
    ::-webkit-scrollbar {{ width: 8px; height: 8px; }}
    ::-webkit-scrollbar-thumb {{ background: rgba(45,106,79,.32); border-radius: 999px; }}

    /* ── Responsive ── */
    @media (max-width: 760px) {{
      body::before {{ opacity: .26; }}
      .shell {{ flex-direction: column; height: auto; min-height: 100vh; }}
      .sidebar {{ width: 100%; min-width: unset; flex-direction: row; height: auto; border-right: none; border-bottom: 1px solid rgba(149,213,178,.14); overflow-x: auto; }}
      .logo, .sidebar-foot {{ display: none; }}
      .nav {{ display: flex; flex-direction: row; padding: 8px; gap: 6px; }}
      .nav-item {{ white-space: nowrap; margin: 0; padding: 10px 12px; }}
      .nav-item.active {{ transform: none; }}
      .topbar {{ height: 58px; padding: 0 20px; }}
      .content {{ padding: 22px 20px 40px; }}
      html, body, .main {{ overflow: auto; }}
      .card {{ border-radius: 22px; padding: 20px; }}
      .stat-grid {{ grid-template-columns: repeat(auto-fill, minmax(140px, 1fr)); }}
      .kv-key {{ width: 130px; }}
    }}

    @media (prefers-reduced-motion: reduce) {{
      *, *::before, *::after {{ animation-duration: .001ms !important; animation-iteration-count: 1 !important; transition-duration: .001ms !important; }}
    }}
  </style>
</head>
<body>
<div class=\"shell\">

  <aside class=\"sidebar\">
    <div class=\"logo\">
      <div class=\"logo-name\">Homelab</div>
      <div class=\"logo-sub\">control plane</div>
    </div>
    <nav class=\"nav\">
      <div class=\"nav-item active\" data-sec=\"status\">
        <span class=\"nav-icon\">&#9672;</span>Status
      </div>
      <div class=\"nav-item\" data-sec=\"network\">
        <span class=\"nav-icon\">&#8863;</span>Network
      </div>
      <div class=\"nav-item\" data-sec=\"services\">
        <span class=\"nav-icon\">&#8853;</span>Services
      </div>
      <div class=\"nav-item\" data-sec=\"extensions\">
        <span class=\"nav-icon\">&#8862;</span>Extensions
      </div>
      <div class=\"nav-item\" data-sec=\"secrets\">
        <span class=\"nav-icon\">&#9678;</span>Secrets
        <span class=\"nav-badge hidden\" id=\"pending-badge\">0</span>
      </div>
      <div class=\"nav-item\" data-sec=\"deployd\">
        <span class=\"nav-icon\">&#10227;</span>Deployd
      </div>
      <div class=\"nav-item\" data-sec=\"ssh\">
        <span class=\"nav-icon\">&#8862;</span>SSH Keys
      </div>
    </nav>
    <div class=\"sidebar-foot\"><span>{html.escape(cfg['hostname'])}</span></div>
  </aside>

  <div class=\"main\">
    <div class=\"topbar\">
      <div class=\"topbar-label\">/ <span id=\"topbar-label\">Status</span></div>
    </div>
    <div class=\"content\">

      <!-- ── Status ── -->
      <div class=\"section active\" id=\"section-status\">
        <div class=\"stat-grid\" id=\"status-stats\">
          <div class=\"stat-card\"><div class=\"stat-label\">Loading</div><div class=\"stat-value\">…</div></div>
        </div>
        <div class=\"card\">
          <div class=\"card-title\">System</div>
          <table class=\"kv-table\" id=\"status-detail\"></table>
        </div>
      </div>

      <!-- ── Network ── -->
      <div class=\"section\" id=\"section-network\">
        <div class=\"deploy-notice\">
          &#9888; <strong>Saves overlay only.</strong> Changes do not take effect until a deployd candidate is built and confirmed by the operator.
        </div>
        <div class=\"card\">
          <fieldset>
            <legend>Domain &amp; ACME</legend>
            <div class=\"field\" style=\"margin-top:8px\">
              <label for=\"network-domain\">Base domain <span class=\"hint\">e.g. mundus.in</span></label>
              <input id=\"network-domain\" placeholder=\"mundus.in\" />
            </div>
            <div class=\"field\">
              <label for=\"network-acme-email\">ACME email <span class=\"hint\">for TLS certificate requests</span></label>
              <input id=\"network-acme-email\" placeholder=\"operator@example.com\" />
            </div>
          </fieldset>
          <fieldset>
            <legend>DNS</legend>
            <div class=\"field\" style=\"margin-top:8px\">
              <label for=\"network-dns-upstreams\">Upstream servers <span class=\"hint\">one per line or comma-separated, max 8</span></label>
              <textarea id=\"network-dns-upstreams\" rows=\"3\" placeholder=\"1.1.1.1&#10;8.8.8.8\"></textarea>
            </div>
          </fieldset>
          <fieldset>
            <legend>Cloudflare</legend>
            <div class=\"field\" style=\"margin-top:8px\">
              <label for=\"network-cloudflare-zone\">Zone</label>
              <input id=\"network-cloudflare-zone\" placeholder=\"mundus.in\" />
            </div>
            <div class=\"field\">
              <label for=\"network-cloudflare-address\">Public DNS address <span class=\"hint\">IPv4 for A records</span></label>
              <input id=\"network-cloudflare-address\" placeholder=\"203.0.113.10\" />
            </div>
            <div class=\"field\">
              <label for=\"network-cloudflare-proxied\">Public proxied</label>
              <select id=\"network-cloudflare-proxied\">
                <option value=\"\">inherit / unset</option>
                <option value=\"true\">true &#8212; orange cloud</option>
                <option value=\"false\">false &#8212; DNS only</option>
              </select>
            </div>
          </fieldset>
          <fieldset class=\"reserved-fs\">
            <legend>Cloudflared <span class=\"badge-reserved\">planning only</span></legend>
            <p style=\"font-size:11px;color:var(--text-3);margin:6px 0 10px\">Reserved in the overlay schema for a future slice; not editable here and has no backend effect yet. No token input is available here.</p>
            <div class=\"field\">
              <label for=\"network-cloudflared-enable\">Enable tunnel</label>
              <input id=\"network-cloudflared-enable\" disabled placeholder=\"(not yet active)\" />
            </div>
            <div class=\"field\">
              <label for=\"network-cloudflared-tunnel-name\">Tunnel name</label>
              <input id=\"network-cloudflared-tunnel-name\" disabled placeholder=\"(not yet active)\" />
            </div>
            <div class=\"field\">
              <label for=\"network-cloudflared-token-secret\">Token secret request</label>
              <input id=\"network-cloudflared-token-secret\" disabled placeholder=\"(not yet active)\" />
            </div>
          </fieldset>
          <div class=\"save-row\">
            <button class=\"btn btn-primary\" id=\"save-network-btn\" onclick=\"saveNetwork()\">Save network overlay</button>
            <span id=\"network-save-status\"></span>
          </div>
          <pre id=\"network-result\" class=\"hidden\"></pre>
        </div>
      </div>

      <!-- ── Services ── -->
      <div class=\"section\" id=\"section-services\">
        <div class=\"card\">
          <div class=\"card-title\">Published endpoints</div>
          <div id=\"services\">Loading&#8230;</div>
        </div>
      </div>

      <!-- ── Extensions ── -->
      <div class=\"section\" id=\"section-extensions\">
        <div class=\"card\">
          <div class=\"card-title\">Extension requests</div>
          <p style=\"font-size:12px;color:var(--text-2);margin-bottom:14px\">
            Review AI/MCP-created extension proposals and approve validated requests for candidate deploy eligibility. Deploy/confirm/rollback are intentionally not exposed here.
          </p>
          <div id=\"extension-requests\">Loading&#8230;</div>
          <pre id=\"extension-result\" class=\"hidden\"></pre>
        </div>
      </div>

      <!-- ── Secrets ── -->
      <div class=\"section\" id=\"section-secrets\">
        <div class=\"card\">
          <div class=\"card-title\">Fulfill a secret</div>
          <div class=\"write-only-notice\">Values are write-only and never displayed. This form fulfills secrets; it does not show stored contents.</div>
          <div class=\"field\">
            <label for=\"secret-name\">Secret</label>
            <select id=\"secret-name\"></select>
          </div>
          <div class=\"field\">
            <label for=\"secret-value\">Value <span class=\"hint\">cleared after submit</span></label>
            <textarea id=\"secret-value\" rows=\"3\" placeholder=\"paste secret value&#8230;\"></textarea>
          </div>
          <div class=\"save-row\">
            <button class=\"btn btn-amber\" onclick=\"fulfillSecret()\">Fulfill secret</button>
          </div>
          <pre id=\"secret-result\" class=\"hidden\"></pre>
        </div>
        <div class=\"card\">
          <div class=\"card-title\">Secret inventory</div>
          <div id=\"secrets\">Loading&#8230;</div>
        </div>
      </div>

      <!-- ── Deployd ── -->
      <div class=\"section\" id=\"section-deployd\">
        <div class=\"card\">
          <div class=\"card-title\">Deploy actions</div>
          <p style=\"font-size:12px;color:var(--text-2);margin-bottom:14px\">
            Managed deploy path: request &#8594; verify &#8594; confirm/rollback via deployd.<br />
            Do not use <code>nixos-rebuild switch</code> for managed rollouts.
          </p>
          <div id=\"deployd-status\">Loading&#8230;</div>
          <div class=\"save-row\">
            <button class=\"btn btn-primary\" id=\"deploy-request-btn\" onclick=\"deploy()\">&#10227; Request deploy</button>
            <button class=\"btn btn-primary hidden\" id=\"deploy-confirm-btn\" onclick=\"confirmDeploy()\">&#10003; Confirm</button>
            <button class=\"btn btn-amber hidden\" id=\"deploy-rollback-btn\" onclick=\"rollbackDeploy()\">&#8634; Rollback</button>
            <button class=\"btn\" id=\"deploy-refresh-btn\" onclick=\"refreshDeployd(true)\">Refresh status</button>
            <span id=\"deploy-status\"></span>
          </div>
          <pre id=\"deploy-result\" class=\"hidden\"></pre>
        </div>
      </div>

      <!-- ── SSH Keys ── -->
      <div class=\"section\" id=\"section-ssh\">
        <div class=\"card\">
          <div class=\"card-title\">Authorized keys</div>
          <div id=\"ssh-list\">Loading&#8230;</div>
        </div>
        <div class=\"card\">
          <div class=\"card-title\">Add key</div>
          <div class=\"field\">
            <label for=\"ssh-user\">User</label>
            <select id=\"ssh-user\">
              <option value=\"root\">root</option>
              <option value=\"tanmay\">tanmay</option>
            </select>
          </div>
          <div class=\"field\">
            <label for=\"ssh-key\">Public key</label>
            <textarea id=\"ssh-key\" rows=\"3\" placeholder=\"ssh-ed25519 AAAA&#8230; comment\"></textarea>
          </div>
          <div class=\"save-row\">
            <button class=\"btn btn-primary\" onclick=\"addKey()\">Add SSH key</button>
            <span id=\"ssh-result\"></span>
          </div>
        </div>
      </div>

    </div>
  </div>
</div>
<script>
  // ── Nav switching ──
  const navItems = document.querySelectorAll('.nav-item');
  const sections = document.querySelectorAll('.section');
  navItems.forEach(item => {{
    item.addEventListener('click', () => {{
      navItems.forEach(n => n.classList.remove('active'));
      sections.forEach(s => s.classList.remove('active'));
      item.classList.add('active');
      document.getElementById('section-' + item.dataset.sec).classList.add('active');
      document.getElementById('topbar-label').textContent = item.textContent.trim();
    }});
  }});

  // ── API helpers ──
  async function getJson(path) {{
    const r = await fetch(path);
    return r.json();
  }}
  async function postJson(path, payload) {{
    const r = await fetch(path, {{ method: 'POST', headers: {{'Content-Type': 'application/json'}}, body: JSON.stringify(payload) }});
    return r.json();
  }}
  function escapeHtml(v) {{
    return String(v ?? '').replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;').replaceAll("'",'&#39;');
  }}
  function chip(text, cls) {{ return `<span class="chip ${{cls || ''}}">${{escapeHtml(text)}}</span>`; }}

  const DEPLOYD_ACTIVE_STATES = new Set(['building', 'switching', 'verifying', 'awaiting_confirmation', 'rollback_pending']);
  let deploydPollHandle = null;

  function normalizeDeploydStatus(payload) {{
    const top = (payload && typeof payload === 'object') ? payload : {{}};
    const nested = (top.state && typeof top.state === 'object') ? top.state : null;
    const status = nested && typeof nested.status === 'string'
      ? nested.status
      : (typeof top.status === 'string' ? top.status : 'unknown');
    const deploymentId = nested && Object.prototype.hasOwnProperty.call(nested, 'deploymentId')
      ? nested.deploymentId
      : (Object.prototype.hasOwnProperty.call(top, 'deploymentId') ? top.deploymentId : null);
    const rollbackDeadline = nested && Object.prototype.hasOwnProperty.call(nested, 'rollbackDeadline')
      ? nested.rollbackDeadline
      : (Object.prototype.hasOwnProperty.call(top, 'rollbackDeadline') ? top.rollbackDeadline : null);
    const lastError = nested && nested.lastError
      ? nested.lastError
      : (top.lastError || top.error || null);
    return {{
      payload: top,
      state: nested || top,
      status,
      deploymentId,
      rollbackDeadline,
      lastError,
    }};
  }}

  function deploydStatusChip(status) {{
    if (status === 'stable') return chip(status, 'chip-present');
    if (status === 'awaiting_confirmation') return chip(status, 'chip-vpn');
    if (status === 'building' || status === 'switching' || status === 'verifying' || status === 'rollback_pending') return chip(status, 'chip-pending');
    if (status === 'failed' || status === 'rolled_back') return chip(status, 'chip-pub');
    return chip(status);
  }}

  function setDeployFeedback(payload, ok, message) {{
    const status = document.getElementById('deploy-status');
    const pre = document.getElementById('deploy-result');
    status.className = ok ? 'save-ok' : 'save-err';
    status.textContent = message;
    if (payload !== undefined) {{
      pre.textContent = JSON.stringify(payload, null, 2);
      pre.classList.remove('hidden');
    }}
  }}

  function renderDeployd(payload) {{
    const root = document.getElementById('deployd-status');
    const requestBtn = document.getElementById('deploy-request-btn');
    const confirmBtn = document.getElementById('deploy-confirm-btn');
    const rollbackBtn = document.getElementById('deploy-rollback-btn');
    const info = normalizeDeploydStatus(payload);
    const active = DEPLOYD_ACTIVE_STATES.has(info.status);
    const confirmable = info.status === 'awaiting_confirmation' && !!info.deploymentId;
    requestBtn.disabled = active;
    requestBtn.textContent = active ? 'Deploy active' : '↻ Request deploy';
    requestBtn.title = active ? `Deploy request disabled while state is ${{info.status}}.` : '';
    confirmBtn.classList.toggle('hidden', !confirmable);
    rollbackBtn.classList.toggle('hidden', !confirmable);
    confirmBtn.disabled = !confirmable;
    rollbackBtn.disabled = !confirmable;
    confirmBtn.dataset.deploymentId = info.deploymentId || '';
    rollbackBtn.dataset.deploymentId = info.deploymentId || '';
    const note = confirmable
      ? '<p style="font-size:11px;color:var(--text-2);margin-top:12px">Candidate is awaiting operator confirmation or rollback.</p>'
      : (active ? `<p style="font-size:11px;color:var(--text-2);margin-top:12px">Deploy request is disabled while state is ${{escapeHtml(info.status)}}.</p>` : '');
    const errorHtml = info.lastError
      ? `<div class="write-only-notice" style="margin-top:12px">${{escapeHtml(info.lastError)}}</div>`
      : '';
    root.innerHTML = `
      <div class="summary-row">
        ${{deploydStatusChip(info.status)}}
        ${{info.deploymentId ? chip('deployment: ' + info.deploymentId) : ''}}
        ${{info.rollbackDeadline ? chip('deadline: ' + info.rollbackDeadline) : ''}}
      </div>
      <table class="kv-table">
        <tr><td class="kv-key">Status</td><td class="kv-val">${{escapeHtml(info.status)}}</td></tr>
        <tr><td class="kv-key">Deployment ID</td><td class="kv-val">${{escapeHtml(info.deploymentId || '—')}}</td></tr>
        <tr><td class="kv-key">Rollback deadline</td><td class="kv-val">${{escapeHtml(info.rollbackDeadline || '—')}}</td></tr>
      </table>
      ${{note}}
      ${{errorHtml}}`;
  }}

  async function refreshDeployd(showError = false) {{
    try {{
      const payload = await getJson('/api/deployd/status');
      renderDeployd(payload);
      return payload;
    }} catch (e) {{
      if (showError) setDeployFeedback({{ ok: false, error: e.message }}, false, '✗ Could not refresh deployd status: ' + e.message);
      return null;
    }}
  }}

  // ── Status ──
  function renderStatus(s) {{
    const stats = document.getElementById('status-stats');
    const detail = document.getElementById('status-detail');
    const pending = s.pendingSecretCount || 0;
    const rows = [
      ['Hostname', s.hostname,                                                         ''],
      ['Domain',   s.domain || '—',                                               ''],
      ['Version',  s.version,                                                          ''],
      ['Deployd',  s.deploydEnabled ? 'enabled' : 'disabled',                          s.deploydEnabled ? 'pill pill-green' : 'pill pill-amber'],
      ['Services', String(s.serviceCount ?? '—'),                                 ''],
      ['Pending',  String(pending) + (pending ? ' secret' + (pending > 1 ? 's' : '') : ' secrets'), pending ? 'pill pill-amber' : ''],
    ];
    stats.innerHTML = rows.map(([label, val, cls]) => `
      <div class="stat-card">
        <div class="stat-label">${{escapeHtml(label)}}</div>
        <div class="stat-value">${{cls ? `<span class="${{cls}}">${{escapeHtml(val)}}</span>` : escapeHtml(val)}}</div>
      </div>`).join('');
    detail.innerHTML = [
      ['DNS records',     String(s.dnsRecordCount     ?? '—')],
      ['Secret requests', String(s.secretRequestCount ?? '—')],
    ].map(([k,v]) => `<tr><td class="kv-key">${{escapeHtml(k)}}</td><td class="kv-val">${{escapeHtml(v)}}</td></tr>`).join('');
    const badge = document.getElementById('pending-badge');
    badge.textContent = pending;
    badge.classList.toggle('hidden', !pending);
  }}

  // ── SSH Keys ──
  function renderKeys(ssh) {{
    const root = document.getElementById('ssh-list');
    const users = Object.entries(ssh);
    if (!users.length) {{ root.innerHTML = '<p style="color:var(--text-3)">No managed users.</p>'; return; }}
    root.innerHTML = users.map(([user, cfg]) => {{
      const keys = cfg.authorizedKeys || [];
      const keyHtml = keys.length
        ? keys.map(k => {{
            const parts = k.split(' ');
            const type    = parts[0] || '';
            const comment = parts.length > 2 ? parts.slice(2).join(' ') : '';
            const fp      = parts[1] ? parts[1].slice(0, 36) + '…' : k;
            return `<div class="key-item">
              <div class="key-type">${{escapeHtml(type)}}</div>
              <div class="key-fp">${{escapeHtml(fp)}}</div>
              ${{comment ? `<div class="key-comment">${{escapeHtml(comment)}}</div>` : ''}}
            </div>`;
          }}).join('')
        : '<p style="font-size:11px;color:var(--text-3);padding:6px 0">No authorized keys.</p>';
      return `<div class="group-hdr">${{escapeHtml(user)}}</div>${{keyHtml}}`;
    }}).join('');
  }}

  // ── Services ──
  function accessChip(access) {{
    if (access === 'public')  return chip(access, 'chip-pub');
    if (access === 'lan+vpn') return chip(access, 'chip-vpn');
    return chip(access, 'chip-lan');
  }}
  function renderServices(payload) {{
    const root = document.getElementById('services');
    const services = payload.services || [];
    const byKind = payload.byKind || {{
      service: services.filter(i => i.kind === 'service'),
      app:     services.filter(i => i.kind === 'app'),
    }};
    const summary = payload.summary || {{
      total:  services.length,
      public: services.filter(i => i.access === 'public').length,
      lanVpn: services.filter(i => i.access === 'lan+vpn').length,
      lan:    services.filter(i => i.access === 'lan').length,
    }};
    if (!services.length) {{ root.innerHTML = '<p style="color:var(--text-3)">No published services.</p>'; return; }}
    const renderGroup = (title, items) => {{
      if (!items.length) return '';
      return `<div class="group-hdr">${{escapeHtml(title)}}</div>
        <ul class="item-list">${{items.map(item => `
          <li class="item">
            <div class="item-host">${{escapeHtml(item.host)}}</div>
            <div class="item-upstream">${{escapeHtml(item.upstream)}}</div>
            <div class="item-meta">
              ${{accessChip(item.access)}}
              ${{item.websockets ? chip('websockets') : ''}}
            </div>
          </li>`).join('')}}</ul>`;
    }};
    root.innerHTML = `
      <div class="summary-row">
        ${{chip(summary.total + ' total')}}
        ${{chip(summary.public + ' public', 'chip-pub')}}
        ${{chip(summary.lanVpn + ' lan+vpn', 'chip-vpn')}}
        ${{chip(summary.lan + ' lan', 'chip-lan')}}
      </div>
      ${{renderGroup('Core / packaged services', byKind.service || [])}}
      ${{renderGroup('Apps / custom endpoints', byKind.app || [])}}`;
  }}

  // ── Extension requests ──
  function validationChip(ok) {{ return ok ? chip('validation: ok', 'chip-present') : chip('validation: invalid', 'chip-pending'); }}
  function approvalChip(item) {{
    if (item.approvalFresh) return chip('approval: fresh', 'chip-present');
    if (item.approvalApproved || (item.approval && item.approval.approved)) return chip('approval: stale', 'chip-pending');
    return chip('approval: missing', 'chip-pending');
  }}
  function requestFieldRows(request, detail) {{
    const publish = request.publish || {{}};
    const deployment = detail.deployment || {{}};
    const validation = detail.validation || {{}};
    const approval = detail.approval || {{}};
    const rows = [
      ['Request ID', request.requestId],
      ['Instance ID', request.instanceId],
      ['Target host', request.targetHost],
      ['Source / revision', (request.sourceId || '—') + ' @ ' + (request.revision || '—')],
      ['Pack / mode', (request.packId || '—') + ' / ' + (request.mode || '—')],
      ['Enabled', String(request.enabled)],
      ['Publish', publish.host ? (publish.host + ' / ' + (publish.access || '—')) : '—'],
      ['Validation', validation.ok === true ? 'ok' : (validation.error || 'not ok')],
      ['Approval', approval.approved ? ('approved' + (detail.approvalFresh ? ' / fresh' : ' / stale')) : 'not approved'],
      ['Approved at', approval.approvedAt || '—'],
      ['Deployment', deployment.status ? (deployment.status + (deployment.deploymentId ? ' / ' + deployment.deploymentId : '')) : '—'],
    ];
    return rows.map(([k,v]) => `<tr><td class="kv-key">${{escapeHtml(k)}}</td><td class="kv-val">${{escapeHtml(v)}}</td></tr>`).join('');
  }}
  async function renderExtensionRequests(payload) {{
    const root = document.getElementById('extension-requests');
    const items = payload.items || [];
    if (!items.length) {{ root.innerHTML = '<p style="color:var(--text-3)">No extension requests.</p>'; return; }}
    const detailResults = await Promise.all(items.map(async item => {{
      try {{ return await getJson('/api/extensions/requests/' + encodeURIComponent(item.requestId)); }}
      catch (e) {{ return {{ ok: false, error: e.message, request: {{ requestId: item.requestId }} }}; }}
    }}));
    root.innerHTML = `
      <div class="summary-row">
        ${{chip((payload.summary && payload.summary.total || items.length) + ' total')}}
        ${{chip((payload.summary && payload.summary.validated || 0) + ' valid', 'chip-present')}}
        ${{chip((payload.summary && payload.summary.invalid || 0) + ' invalid', 'chip-pending')}}
      </div>
      <ul class="item-list">${{detailResults.map(detail => {{
        const request = detail.request || {{}};
        const approved = detail.approval && detail.approval.approved === true;
        const canApprove = detail.ok !== false && detail.validation && detail.validation.ok === true && !detail.approvalFresh;
        const errors = detail.validation && Array.isArray(detail.validation.errors) && detail.validation.errors.length
          ? `<div class="item-desc">${{escapeHtml(detail.validation.errors.join('; '))}}</div>` : '';
        return `<li class="item">
          <div class="item-host">${{escapeHtml(request.requestId || 'unknown request')}}</div>
          <div class="item-meta">
            ${{validationChip(detail.validation && detail.validation.ok === true)}}
            ${{approvalChip(detail)}}
            ${{request.publish && request.publish.access ? accessChip(request.publish.access) : ''}}
            ${{detail.deployment && detail.deployment.status ? chip('deploy: ' + detail.deployment.status) : ''}}
          </div>
          ${{errors}}
          <table class="kv-table" style="margin-top:10px">${{requestFieldRows(request, detail)}}</table>
          <div class="save-row">
            <button class="btn btn-primary" data-request-id="${{escapeHtml(request.requestId)}}" onclick="approveExtensionRequest(this)" ${{canApprove ? '' : 'disabled'}}>Approve request</button>
            ${{approved ? '<span class="save-ok">approved</span>' : '<span style="color:var(--text-3);font-size:12px">approval required before deploy eligibility</span>'}}
          </div>
        </li>`;
      }}).join('')}}</ul>`;
  }}
  async function approveExtensionRequest(btn) {{
    const requestId = btn.dataset.requestId;
    const result = document.getElementById('extension-result');
    btn.disabled = true;
    btn.textContent = 'Approving…';
    try {{
      const payload = await postJson('/api/extensions/requests/' + encodeURIComponent(requestId) + '/approve', {{}});
      result.textContent = JSON.stringify(payload, null, 2);
      result.classList.remove('hidden');
      await refreshExtensions();
    }} catch (e) {{
      result.textContent = JSON.stringify({{ ok: false, error: e.message }}, null, 2);
      result.classList.remove('hidden');
    }}
  }}
  async function refreshExtensions() {{
    const payload = await getJson('/api/extensions/requests');
    await renderExtensionRequests(payload);
    return payload;
  }}

  // ── Secrets ──
  function renderSecrets(payload) {{
    const root   = document.getElementById('secrets');
    const select = document.getElementById('secret-name');
    const inventory = payload.inventory || {{}};
    const items = payload.items || Object.entries(inventory).map(([name, item]) => ({{ name, ...item }}));
    const summary = payload.summary || {{
      total:   items.length,
      pending: items.filter(i => !i.exists).length,
      present: items.filter(i =>  i.exists).length,
    }};
    select.innerHTML = items.map(i => {{
      const status = i.exists ? 'present' : 'pending';
      return `<option value="${{escapeHtml(i.name)}}">${{escapeHtml(i.name)}} [${{status}}]</option>`;
    }}).join('');
    if (!items.length) {{ root.innerHTML = '<p style="color:var(--text-3)">No secret requests.</p>'; return; }}
    const renderGroup = (title, entries) => {{
      if (!entries.length) return '';
      return `<div class="group-hdr">${{escapeHtml(title)}}</div>
        <ul class="item-list">${{entries.map(i => {{
          const desc = i.description ? `<div class="item-desc">${{escapeHtml(i.description)}}</div>` : '';
          const sc   = i.exists ? 'chip-present' : 'chip-pending';
          const st   = i.exists ? 'present' : 'pending';
          return `<li class="item">
            <div class="item-host">${{escapeHtml(i.name)}}</div>
            ${{desc}}
            <div class="item-meta">
              <span class="chip ${{sc}}">${{st}}</span>
              ${{i.requestedBy ? chip('req: ' + i.requestedBy) : ''}}
              ${{i.app ? chip('app: ' + i.app) : ''}}
            </div>
          </li>`;
        }}).join('')}}</ul>`;
    }};
    root.innerHTML = `
      <div class="summary-row">
        ${{chip(summary.total + ' total')}}
        ${{chip(summary.pending + ' pending', 'chip-pending')}}
        ${{chip(summary.present + ' present', 'chip-present')}}
      </div>
      ${{renderGroup('Pending', items.filter(i => !i.exists))}}
      ${{renderGroup('Present', items.filter(i => i.exists))}}`;
  }}

  // ── Secret fulfillment ──
  async function fulfillSecret() {{
    const result = document.getElementById('secret-result');
    const payload = await postJson('/api/secrets/fulfill', {{
      secretName: document.getElementById('secret-name').value,
      value: document.getElementById('secret-value').value,
    }});
    result.textContent = JSON.stringify(payload, null, 2);
    result.classList.remove('hidden');
    document.getElementById('secret-value').value = '';
    await refresh();
  }}

  // ── Network ──
  function parseNullableString(v) {{ const t = String(v || '').trim(); return t || null; }}
  function parseNullableBool(v)   {{ return v === '' ? null : v === 'true'; }}
  function parseDnsUpstreams(v)   {{
    const items = String(v || '').split(/[\\n,]/).map(s => s.trim()).filter(Boolean);
    return items.length ? items : null;
  }}
  function populateNetwork(payload) {{
    const n = payload.network || {{}};
    document.getElementById('network-domain').value             = (n.domain     && n.domain.base)             || payload.effectiveDomain || '';
    document.getElementById('network-acme-email').value         = (n.acme       && n.acme.email)               || '';
    document.getElementById('network-dns-upstreams').value      = ((n.dns       && n.dns.upstreamServers)      || []).join('\\n');
    document.getElementById('network-cloudflare-zone').value    = (n.cloudflare && n.cloudflare.zone)          || '';
    document.getElementById('network-cloudflare-address').value = (n.cloudflare && n.cloudflare.publicDnsAddress) || '';
    const proxied = n.cloudflare ? n.cloudflare.publicProxied : null;
    document.getElementById('network-cloudflare-proxied').value = proxied == null ? '' : String(proxied);
  }}
  async function saveNetwork() {{
    const btn    = document.getElementById('save-network-btn');
    const status = document.getElementById('network-save-status');
    const pre    = document.getElementById('network-result');
    btn.disabled = true; btn.textContent = 'Saving…';
    status.className = ''; status.textContent = '';
    pre.classList.add('hidden');
    try {{
      const payload = await postJson('/api/config/network', {{
        domain:     {{ base: parseNullableString(document.getElementById('network-domain').value) }},
        acme:       {{ email: parseNullableString(document.getElementById('network-acme-email').value) }},
        dns:        {{ upstreamServers: parseDnsUpstreams(document.getElementById('network-dns-upstreams').value) }},
        cloudflare: {{
          zone:             parseNullableString(document.getElementById('network-cloudflare-zone').value),
          publicDnsAddress: parseNullableString(document.getElementById('network-cloudflare-address').value),
          publicProxied:    parseNullableBool(document.getElementById('network-cloudflare-proxied').value),
        }},
      }});
      if (payload.ok) {{
        status.className = 'save-ok';
        status.textContent = '✓ Overlay saved — deploy through deployd to apply.';
        await refresh();
      }} else {{
        status.className = 'save-err';
        status.textContent = '✗ ' + (payload.error || 'unknown error');
        pre.textContent = JSON.stringify(payload, null, 2);
        pre.classList.remove('hidden');
      }}
    }} catch(e) {{
      status.className = 'save-err';
      status.textContent = '✗ Request failed: ' + e.message;
    }} finally {{
      btn.disabled = false; btn.textContent = 'Save network overlay';
    }}
  }}

  // ── SSH ──
  async function addKey() {{
    const result  = document.getElementById('ssh-result');
    const payload = await postJson('/api/config/ssh-key/add', {{
      user: document.getElementById('ssh-user').value,
      publicKey: document.getElementById('ssh-key').value,
    }});
    result.className  = payload.ok ? 'save-ok' : 'save-err';
    result.textContent = payload.ok ? '✓ Key added' : ('✗ ' + (payload.error || 'error'));
    document.getElementById('ssh-key').value = '';
    await refresh();
  }}

  // ── Deploy ──
  async function deploy() {{
    const btn = document.getElementById('deploy-request-btn');
    btn.disabled = true;
    btn.textContent = 'Requesting…';
    try {{
      const payload = await postJson('/api/deployd/deploy', {{}});
      const info = normalizeDeploydStatus(payload);
      if (payload.ok) {{
        const msg = info.status === 'awaiting_confirmation'
          ? `✓ Deploy candidate requested — awaiting confirmation (${{info.deploymentId || 'no id'}}).`
          : `✓ Deploy request accepted — state is ${{info.status}}.`;
        setDeployFeedback(payload, true, msg);
      }} else {{
        setDeployFeedback(payload, false, '✗ ' + (payload.error || 'deploy request failed'));
      }}
    }} catch (e) {{
      setDeployFeedback({{ ok: false, error: e.message }}, false, '✗ Request failed: ' + e.message);
    }} finally {{
      await refreshDeployd();
    }}
  }}

  async function confirmDeploy() {{
    const btn = document.getElementById('deploy-confirm-btn');
    const deploymentId = btn.dataset.deploymentId;
    btn.disabled = true;
    try {{
      const payload = await postJson('/api/deployd/confirm', {{ deploymentId }});
      if (payload.ok) {{
        setDeployFeedback(payload, true, `✓ Deployment confirmed — state is ${{payload.status || 'stable'}}.`);
      }} else {{
        setDeployFeedback(payload, false, '✗ ' + (payload.error || 'deployment confirm failed'));
      }}
    }} catch (e) {{
      setDeployFeedback({{ ok: false, error: e.message }}, false, '✗ Confirm failed: ' + e.message);
    }} finally {{
      await refreshDeployd();
    }}
  }}

  async function rollbackDeploy() {{
    const btn = document.getElementById('deploy-rollback-btn');
    const deploymentId = btn.dataset.deploymentId;
    btn.disabled = true;
    try {{
      const payload = await postJson('/api/deployd/rollback', {{ deploymentId }});
      if (payload.ok) {{
        setDeployFeedback(payload, true, `✓ Rollback requested — state is ${{payload.status || payload.message || 'updated'}}.`);
      }} else {{
        setDeployFeedback(payload, false, '✗ ' + (payload.error || 'rollback request failed'));
      }}
    }} catch (e) {{
      setDeployFeedback({{ ok: false, error: e.message }}, false, '✗ Rollback failed: ' + e.message);
    }} finally {{
      await refreshDeployd();
    }}
  }}

  // ── Refresh (parallel fetches) ──
  async function refresh() {{
    const [status, managed, network, services, extensions, secrets, deployd] = await Promise.all([
      getJson('/api/status'),
      getJson('/api/user-managed'),
      getJson('/api/config/network'),
      getJson('/api/services'),
      getJson('/api/extensions/requests'),
      getJson('/api/secrets/inventory'),
      getJson('/api/deployd/status'),
    ]);
    renderStatus(status);
    renderKeys(managed.ssh || {{}});
    populateNetwork(network);
    renderServices(services);
    await renderExtensionRequests(extensions);
    renderSecrets(secrets);
    renderDeployd(deployd);
    if (deploydPollHandle === null) {{
      deploydPollHandle = window.setInterval(() => {{ refreshDeployd(); }}, 5000);
    }}
  }}

  refresh();
</script>
</body>
</html>"""


class Handler(BaseHTTPRequestHandler):
    server_version = "homelab-control-plane/0.2"

    def _send(self, status, payload, content_type="application/json; charset=utf-8"):
        if isinstance(payload, (dict, list)):
            body = json.dumps(payload, indent=2, sort_keys=True).encode("utf-8")
        elif isinstance(payload, str):
            body = payload.encode("utf-8")
        else:
            body = payload
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _read_json(self):
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length) if length else b"{}"
        return json.loads(raw.decode("utf-8") or "{}")

    def _config(self):
        return self.server.runtime_config

    def _actor_label(self):
        return getattr(self, "_auth_actor", "anonymous")

    def _require_scope(self, scope):
        cfg = self._config()
        tokens = cfg.get("authTokens", {})
        if not tokens:
            self._auth_actor = "anonymous"
            return True

        auth_header = self.headers.get("Authorization", "")
        scheme, _, token = auth_header.partition(" ")
        token = token.strip()
        if scheme.lower() != "bearer" or not token:
            self._send(401, {"ok": False, "error": "missing bearer token"})
            return False

        token_cfg = tokens.get(token)
        if token_cfg is None:
            self._send(401, {"ok": False, "error": "invalid token"})
            return False

        self._auth_actor = token_cfg.get("label", "api-token")
        scopes = set(token_cfg.get("scopes", []))
        if scope not in scopes and "*" not in scopes:
            self._send(403, {"ok": False, "error": "missing required scope", "requiredScope": scope})
            return False
        return True

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        qs = urllib.parse.parse_qs(parsed.query)
        cfg = self._config()

        if parsed.path == "/":
            return self._send(200, dashboard_html(cfg), "text/html; charset=utf-8")

        if parsed.path == "/api/status":
            if not self._require_scope("inventory:read"):
                return
            sync_secret_inventory(cfg)
            payload = {
                "ok": True,
                "hostname": cfg["hostname"],
                "domain": cfg.get("domain"),
                "version": "0.2",
                "deploydEnabled": cfg.get("deploydEnabled", False),
                "serviceCount": len(cfg.get("services", [])),
                "dnsRecordCount": len(cfg.get("dnsRecords", [])),
                "secretRequestCount": len(cfg.get("secretInventory", {})),
                "pendingSecretCount": len(cfg.get("pendingSecrets", [])),
            }
            return self._send(200, payload)

        if parsed.path == "/api/user-managed":
            if not self._require_scope("inventory:read"):
                return
            _all, host_cfg = get_host_user_managed(cfg)
            return self._send(200, {"ok": True, **public_host_user_managed(cfg, host_cfg)})

        if parsed.path == "/api/config/domain":
            if not self._require_scope("inventory:read"):
                return
            _all, host_cfg = get_host_user_managed(cfg)
            network_domain = get_nested(host_cfg, ["network", "domain", "base"])
            legacy_domain = host_cfg.get("domain")
            source = "network.domain.base" if network_domain not in (None, "") else ("domain" if legacy_domain not in (None, "") else None)
            return self._send(200, {"ok": True, "domain": effective_domain_for_host(host_cfg), "source": source})

        if parsed.path == "/api/config/network":
            if not self._require_scope("inventory:read"):
                return
            _all, host_cfg = get_host_user_managed(cfg)
            return self._send(200, {
                "ok": True,
                "effectiveDomain": effective_domain_for_host(host_cfg),
                "legacyDomain": host_cfg.get("domain"),
                "network": normalized_network_config(host_cfg.get("network") or {}),
                "reservedFields": [
                    "cloudflared.enable",
                    "cloudflared.tunnelName",
                    "cloudflared.tokenSecretRequest",
                ],
                "deployRequired": True,
            })

        if parsed.path == "/api/services":
            if not self._require_scope("inventory:read"):
                return
            services = list(cfg.get("services", []))
            by_kind = {
                "service": [item for item in services if item.get("kind") == "service"],
                "app": [item for item in services if item.get("kind") == "app"],
            }
            summary = {
                "total": len(services),
                "services": len(by_kind["service"]),
                "apps": len(by_kind["app"]),
                "public": sum(1 for item in services if item.get("access") == "public"),
                "lanVpn": sum(1 for item in services if item.get("access") == "lan+vpn"),
                "lan": sum(1 for item in services if item.get("access") == "lan"),
                "websockets": sum(1 for item in services if item.get("websockets")),
            }
            return self._send(200, {"ok": True, "services": services, "byKind": by_kind, "summary": summary})

        if parsed.path == "/api/leases":
            if not self._require_scope("inventory:read"):
                return
            return self._send(200, {"ok": True, "leases": parse_leases(cfg["leasesFile"])})

        if parsed.path == "/api/dns":
            if not self._require_scope("inventory:read"):
                return
            return self._send(200, {"ok": True, "records": cfg.get("dnsRecords", [])})

        if parsed.path == "/api/secrets/pending":
            if not self._require_scope("inventory:read"):
                return
            sync_secret_inventory(cfg)
            return self._send(200, {"ok": True, "pending": cfg.get("pendingSecrets", [])})

        if parsed.path == "/api/secrets/inventory":
            if not self._require_scope("inventory:read"):
                return
            inventory = public_secret_inventory(cfg)
            items = [
                {"name": name, **item}
                for name, item in sorted(inventory.items(), key=lambda kv: kv[0])
            ]
            summary = {
                "total": len(items),
                "pending": sum(1 for item in items if not item.get("exists")),
                "present": sum(1 for item in items if item.get("exists")),
            }
            return self._send(200, {"ok": True, "inventory": inventory, "items": items, "summary": summary})

        if parsed.path == "/api/extensions/catalog/sources":
            if not self._require_scope("extensions:read"):
                return
            sources = extension_catalog_sources(cfg)
            return self._send(200, {"ok": True, "sources": sources, "summary": {"total": len(sources)}})

        if parsed.path == "/api/extensions/catalog/packs":
            if not self._require_scope("extensions:read"):
                return
            packs = extension_catalog_packs(cfg)
            return self._send(200, {"ok": True, "packs": packs, "summary": {"total": len(packs)}})

        if parsed.path == "/api/extensions/requests":
            if not self._require_scope("extensions:read"):
                return
            store, error = read_extension_request_store(cfg)
            if error:
                return self._send(error.pop("status", 500), error)
            items = [
                extension_request_summary(cfg, entry)
                for _, entry in sorted(store.get("requests", {}).items(), key=lambda item: item[0])
            ]
            return self._send(200, {"ok": True, "items": items, "summary": {"total": len(items), "validated": sum(1 for item in items if item.get("validationOk")), "invalid": sum(1 for item in items if not item.get("validationOk"))}})

        if parsed.path.startswith("/api/extensions/requests/"):
            if not self._require_scope("extensions:read"):
                return
            request_id = parsed.path.removeprefix("/api/extensions/requests/")
            if not isinstance(request_id, str) or not IDENTIFIER_RE.fullmatch(request_id):
                return self._send(404, {"ok": False, "error": "not found"})
            store, error = read_extension_request_store(cfg)
            if error:
                return self._send(error.pop("status", 500), error)
            entry = store.get("requests", {}).get(request_id)
            if not isinstance(entry, dict):
                return self._send(404, {"ok": False, "error": "extension request not found"})
            return self._send(200, {"ok": True, **entry, "approvalFresh": extension_approval_is_fresh(cfg, entry)})

        if parsed.path == "/api/deployd/status":
            if not self._require_scope("deploy:read"):
                return
            return self._send(200, request_deployd(cfg["deploydBin"], "status"))

        if parsed.path == "/api/deployd/health":
            if not self._require_scope("deploy:read"):
                return
            return self._send(200, request_deployd(cfg["deploydBin"], "healthcheck", {"healthProfiles": cfg.get("healthProfiles", [])}))

        if parsed.path == "/api/logs":
            if not self._require_scope("logs:read:core"):
                return
            unit = qs.get("unit", [None])[0]
            lines = int(qs.get("lines", ["100"])[0])
            if not unit or unit not in cfg.get("allowedLogUnits", []):
                return self._send(400, {"ok": False, "error": "unit not allowed"})
            proc = subprocess.run([cfg["journalctlBin"], "-u", unit, "-n", str(lines), "--no-pager"], text=True, capture_output=True)
            return self._send(200, {"ok": proc.returncode == 0, "unit": unit, "lines": lines, "text": proc.stdout, "stderr": proc.stderr})

        if parsed.path == "/api/logs/service":
            if not self._require_scope("logs:read:core"):
                return
            host = qs.get("host", [None])[0]
            service_logs = cfg.get("serviceLogs", {})
            entry = service_logs.get(host) if host else None
            if not entry or not isinstance(entry, dict):
                return self._send(400, {"ok": False, "error": "service logs not allowed for host", "host": host})
            unit = entry.get("unit")
            if not unit or unit not in cfg.get("allowedLogUnits", []):
                return self._send(400, {"ok": False, "error": "service logs unit not allowed", "host": host})
            lines = parse_service_log_lines(qs.get("lines", ["50"])[0])
            proc = subprocess.run([cfg["journalctlBin"], "-u", unit, "-n", str(lines), "--no-pager"], text=True, capture_output=True)
            payload = {
                "ok": proc.returncode == 0,
                "host": host,
                "kind": entry.get("kind"),
                "access": entry.get("access"),
                "lines": lines,
                "text": sanitize_service_log_text(proc.stdout),
            }
            if proc.returncode != 0:
                payload["error"] = "journalctl failed"
            return self._send(200, payload)

        return self._send(404, {"ok": False, "error": "not found"})

    def do_POST(self):
        parsed = urllib.parse.urlparse(self.path)
        cfg = self._config()
        body = self._read_json()

        if parsed.path == "/api/config/domain":
            if not self._require_scope("config:write:core"):
                return
            domain = (body.get("domain") or "").strip()
            if not domain or not is_valid_domain(domain):
                return self._send(400, {"ok": False, "error": "invalid domain"})
            data, host_cfg = get_host_user_managed(cfg)
            network_cfg = normalized_network_config(host_cfg.get("network") or {})
            network_cfg["domain"]["base"] = domain
            apply_network_overlay(data, cfg, host_cfg, network_cfg, clear_legacy_domain=True)
            write_user_managed(cfg, data)
            return self._send(200, {"ok": True, "domain": domain, "source": "network.domain.base", "file": cfg["userManagedFile"]})

        if parsed.path == "/api/config/network":
            if not self._require_scope("config:write:core"):
                return
            data, host_cfg = get_host_user_managed(cfg)
            validated_network, error = validate_network_payload(body, host_cfg.get("network") or {})
            if error:
                return self._send(400, {"ok": False, "error": error})
            clear_legacy_domain = False
            payload = body.get("network") if isinstance(body, dict) and "network" in body else body
            if isinstance(payload, dict) and "domain" in payload:
                clear_legacy_domain = True
            apply_network_overlay(data, cfg, host_cfg, validated_network, clear_legacy_domain=clear_legacy_domain)
            write_user_managed(cfg, data)
            return self._send(200, {
                "ok": True,
                "effectiveDomain": validated_network["domain"]["base"] if validated_network["domain"]["base"] is not None else effective_domain_for_host(data[cfg["hostname"]]),
                "network": validated_network,
                "reservedFields": [
                    "cloudflared.enable",
                    "cloudflared.tunnelName",
                    "cloudflared.tokenSecretRequest",
                ],
                "deployRequired": True,
                "file": cfg["userManagedFile"],
            })

        if parsed.path == "/api/config/ssh-key/add":
            if not self._require_scope("config:write:core"):
                return
            user = body.get("user")
            public_key = (body.get("publicKey") or "").strip()
            if user not in cfg.get("managedUsers", []):
                return self._send(400, {"ok": False, "error": "user not allowed"})
            if not public_key or not SSH_KEY_RE.fullmatch(public_key):
                return self._send(400, {"ok": False, "error": "invalid ssh public key"})
            data, host_cfg = get_host_user_managed(cfg)
            data.setdefault(cfg["hostname"], host_cfg)
            ssh_cfg = data[cfg["hostname"]].setdefault("ssh", {})
            user_cfg = ssh_cfg.setdefault(user, {})
            keys = user_cfg.setdefault("authorizedKeys", [])
            if public_key not in keys:
                keys.append(public_key)
            write_user_managed(cfg, data)
            return self._send(200, {"ok": True, "user": user, "authorizedKeys": keys})

        if parsed.path == "/api/config/ssh-key/remove":
            if not self._require_scope("config:write:core"):
                return
            user = body.get("user")
            public_key = (body.get("publicKey") or "").strip()
            if user not in cfg.get("managedUsers", []):
                return self._send(400, {"ok": False, "error": "user not allowed"})
            data, host_cfg = get_host_user_managed(cfg)
            data.setdefault(cfg["hostname"], host_cfg)
            keys = data[cfg["hostname"]].setdefault("ssh", {}).setdefault(user, {}).setdefault("authorizedKeys", [])
            keys = [k for k in keys if k != public_key]
            data[cfg["hostname"]]["ssh"][user]["authorizedKeys"] = keys
            write_user_managed(cfg, data)
            return self._send(200, {"ok": True, "user": user, "authorizedKeys": keys})

        if parsed.path == "/api/secrets/fulfill":
            if not self._require_scope("secrets:write"):
                return
            result = fulfill_secret(cfg, body.get("secretName"), body.get("value"))
            return self._send(result.pop("status", 200), result)

        if parsed.path == "/api/extensions/requests":
            if not self._require_scope("extensions:write"):
                return
            entry, error = upsert_extension_request(cfg, body, self._actor_label())
            if error:
                return self._send(error.pop("status", 400), error)
            return self._send(200, {"ok": True, **entry})

        if parsed.path.startswith("/api/extensions/requests/") and parsed.path.endswith("/validate"):
            if not self._require_scope("extensions:write"):
                return
            request_id = parsed.path.removeprefix("/api/extensions/requests/").removesuffix("/validate")
            request_id = request_id.rstrip("/")
            if not isinstance(request_id, str) or not IDENTIFIER_RE.fullmatch(request_id):
                return self._send(404, {"ok": False, "error": "not found"})
            entry, error = revalidate_extension_request(cfg, request_id, self._actor_label())
            if error:
                return self._send(error.pop("status", 400), error)
            return self._send(200, {"ok": True, **entry})

        if parsed.path.startswith("/api/extensions/requests/") and parsed.path.endswith("/approve"):
            if not self._require_scope("extensions:approve"):
                return
            request_id = parsed.path.removeprefix("/api/extensions/requests/").removesuffix("/approve")
            request_id = request_id.rstrip("/")
            if not isinstance(request_id, str) or not IDENTIFIER_RE.fullmatch(request_id):
                return self._send(404, {"ok": False, "error": "not found"})
            entry, error = approve_extension_request(cfg, request_id, self._actor_label())
            if error:
                return self._send(error.pop("status", 400), error)
            return self._send(200, {"ok": True, **entry, "approvalFresh": extension_approval_is_fresh(cfg, entry)})

        if parsed.path.startswith("/api/extensions/requests/") and parsed.path.endswith("/deploy"):
            if not self._require_scope("extensions:deploy"):
                return
            request_id = parsed.path.removeprefix("/api/extensions/requests/").removesuffix("/deploy")
            request_id = request_id.rstrip("/")
            if not isinstance(request_id, str) or not IDENTIFIER_RE.fullmatch(request_id):
                return self._send(404, {"ok": False, "error": "not found"})
            result, error = request_extension_deploy(cfg, request_id, self._actor_label())
            if error:
                return self._send(error.pop("status", 400), error)
            return self._send(200, result)

        if parsed.path.startswith("/api/extensions/requests/") and parsed.path.endswith("/confirm"):
            if not self._require_scope("extensions:confirm"):
                return
            request_id = parsed.path.removeprefix("/api/extensions/requests/").removesuffix("/confirm")
            request_id = request_id.rstrip("/")
            if not isinstance(request_id, str) or not IDENTIFIER_RE.fullmatch(request_id):
                return self._send(404, {"ok": False, "error": "not found"})
            result, error = update_extension_request_deployment_action(cfg, request_id, self._actor_label(), "confirm")
            if error:
                return self._send(error.pop("status", 400), error)
            return self._send(200, result)

        if parsed.path.startswith("/api/extensions/requests/") and parsed.path.endswith("/rollback"):
            if not self._require_scope("extensions:rollback"):
                return
            request_id = parsed.path.removeprefix("/api/extensions/requests/").removesuffix("/rollback")
            request_id = request_id.rstrip("/")
            if not isinstance(request_id, str) or not IDENTIFIER_RE.fullmatch(request_id):
                return self._send(404, {"ok": False, "error": "not found"})
            result, error = update_extension_request_deployment_action(cfg, request_id, self._actor_label(), "rollback", body.get("reason"))
            if error:
                return self._send(error.pop("status", 400), error)
            return self._send(200, result)

        if parsed.path == "/api/deployd/deploy":
            if not self._require_scope("deploy:request"):
                return
            params = {
                "flake": body.get("flake", cfg.get("defaultFlake")),
                "host": body.get("host", cfg.get("hostname")),
                "timeout": body.get("timeout", cfg.get("confirmationTimeout")),
                "healthProfiles": body.get("healthProfiles", cfg.get("healthProfiles", [])),
            }
            return self._send(200, request_deployd(cfg["deploydBin"], "deploy", params))

        if parsed.path == "/api/deployd/confirm":
            if not self._require_scope("deploy:confirm"):
                return
            return self._send(200, request_deployd(cfg["deploydBin"], "confirm", {"deploymentId": body.get("deploymentId")}))

        if parsed.path == "/api/deployd/rollback":
            if not self._require_scope("rollback:request"):
                return
            params = {"deploymentId": body.get("deploymentId"), "reason": body.get("reason", "control-plane")}
            return self._send(200, request_deployd(cfg["deploydBin"], "rollback", params))

        return self._send(501, {"ok": False, "error": "endpoint not implemented yet"})


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", required=True)
    args = parser.parse_args()
    runtime_config = load_json(args.config)
    server = ThreadingHTTPServer((runtime_config["bindAddress"], int(runtime_config["port"])), Handler)
    server.runtime_config = runtime_config
    server.serve_forever()


if __name__ == "__main__":
    main()
