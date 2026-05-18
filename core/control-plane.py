#!/usr/bin/env python3
import argparse
import html
import ipaddress
import json
import os
import re
import subprocess
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

SSH_KEY_RE = re.compile(r"^(ssh-(ed25519|rsa)|ecdsa-sha2-nistp(256|384|521)) [A-Za-z0-9+/=]+(?: .*)?$")
DOMAIN_LABEL_RE = re.compile(r"^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$")
EMAIL_RE = re.compile(r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+$")
MAX_DNS_UPSTREAM_SERVERS = 8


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


def dashboard_html(cfg):
    return f"""<!doctype html>
<html lang=\"en\">
<head>
  <meta charset=\"utf-8\" />
  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1\" />
  <title>Homelab Dashboard</title>
  <style>
    body {{ font-family: system-ui, sans-serif; margin: 24px; background: #0f172a; color: #e2e8f0; }}
    .grid {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(280px, 1fr)); gap: 16px; }}
    .card {{ background: #1e293b; border: 1px solid #334155; border-radius: 16px; padding: 16px; }}
    input, textarea, button, select {{ width: 100%; box-sizing: border-box; margin-top: 8px; padding: 10px; border-radius: 10px; border: 1px solid #475569; background: #0f172a; color: #e2e8f0; }}
    button {{ background: #2563eb; cursor: pointer; }}
    pre {{ white-space: pre-wrap; overflow-wrap: anywhere; background: #020617; padding: 12px; border-radius: 12px; }}
    ul {{ padding-left: 20px; }}
    .muted {{ color: #94a3b8; }}
    fieldset {{ border: 1px solid #334155; border-radius: 10px; padding: 10px 14px; margin-top: 12px; }}
    legend {{ color: #94a3b8; font-size: 0.82em; padding: 0 6px; }}
    .deploy-notice {{ background: #172554; border: 1px solid #1d4ed8; border-radius: 8px; padding: 10px 14px; margin-bottom: 12px; font-size: 0.88em; line-height: 1.5; }}
    .field-hint {{ color: #64748b; font-size: 0.8em; font-weight: normal; margin-left: 4px; }}
    .reserved-fieldset {{ opacity: 0.55; }}
    .badge-reserved {{ background: #1e293b; color: #64748b; font-size: 0.72em; padding: 2px 7px; border-radius: 6px; margin-left: 6px; vertical-align: middle; border: 1px solid #334155; font-weight: normal; }}
    .small {{ font-size: 0.82em; margin: 2px 0 8px; }}
    .status-ok {{ background: #14532d; border: 1px solid #16a34a; color: #bbf7d0; border-radius: 8px; padding: 8px 12px; margin-top: 8px; font-size: 0.88em; }}
    .status-err {{ background: #450a0a; border: 1px solid #dc2626; color: #fca5a5; border-radius: 8px; padding: 8px 12px; margin-top: 8px; font-size: 0.88em; }}
    .hidden {{ display: none; }}
    input:disabled, textarea:disabled {{ opacity: 0.45; cursor: not-allowed; }}
    .summary-grid {{ display: flex; flex-wrap: wrap; gap: 8px; margin: 10px 0 14px; }}
    .summary-chip {{ background: #0f172a; border: 1px solid #334155; border-radius: 999px; padding: 5px 10px; font-size: 0.8em; color: #cbd5e1; }}
    .service-group + .service-group {{ margin-top: 14px; }}
    .service-group h3 {{ margin: 0 0 8px; font-size: 1em; }}
    .service-list {{ list-style: none; padding: 0; margin: 0; }}
    .service-item {{ border: 1px solid #334155; border-radius: 12px; padding: 10px 12px; background: #0b1220; }}
    .service-item + .service-item {{ margin-top: 10px; }}
    .service-meta {{ display: flex; flex-wrap: wrap; gap: 6px; margin-top: 6px; }}
    .access-badge {{ border-radius: 999px; padding: 2px 8px; font-size: 0.76em; border: 1px solid #334155; color: #cbd5e1; background: #172033; }}
    .access-public {{ border-color: #f59e0b; color: #fde68a; }}
    .access-lan-vpn {{ border-color: #3b82f6; color: #bfdbfe; }}
    .access-lan {{ border-color: #10b981; color: #bbf7d0; }}
  </style>
</head>
<body>
  <h1>Homelab Dashboard</h1>
  <p class=\"muted\">Host: {html.escape(cfg['hostname'])}</p>
  <div class=\"grid\">
    <section class=\"card\">
      <h2>Status</h2>
      <pre id=\"status\">Loading…</pre>
    </section>
    <section class=\"card\">
      <h2>Network Settings</h2>
      <div class=\"deploy-notice\">
        <strong>Saves overlay only.</strong> Changes do not take effect until a deployd candidate is built and confirmed by the operator.
      </div>
      <fieldset>
        <legend>Domain &amp; ACME</legend>
        <label for=\"network-domain\">Base domain <span class=\"field-hint\">e.g. mundus.in</span></label>
        <input id=\"network-domain\" placeholder=\"mundus.in\" />
        <label for=\"network-acme-email\">ACME email <span class=\"field-hint\">for TLS certificate requests</span></label>
        <input id=\"network-acme-email\" placeholder=\"operator@example.com\" />
      </fieldset>
      <fieldset>
        <legend>DNS</legend>
        <label for=\"network-dns-upstreams\">Upstream servers <span class=\"field-hint\">one per line or comma-separated, max 8</span></label>
        <textarea id=\"network-dns-upstreams\" rows=\"3\" placeholder=\"1.1.1.1&#10;8.8.8.8\"></textarea>
      </fieldset>
      <fieldset>
        <legend>Cloudflare</legend>
        <label for=\"network-cloudflare-zone\">Zone</label>
        <input id=\"network-cloudflare-zone\" placeholder=\"mundus.in\" />
        <label for=\"network-cloudflare-address\">Public DNS address <span class=\"field-hint\">IPv4 for A records</span></label>
        <input id=\"network-cloudflare-address\" placeholder=\"203.0.113.10\" />
        <label for=\"network-cloudflare-proxied\">Public proxied</label>
        <select id=\"network-cloudflare-proxied\">
          <option value=\"\">inherit / unset</option>
          <option value=\"true\">true — orange cloud</option>
          <option value=\"false\">false — DNS only</option>
        </select>
      </fieldset>
      <fieldset class=\"reserved-fieldset\">
        <legend>Cloudflared <span class=\"badge-reserved\">planning only</span></legend>
        <p class=\"muted small\">Reserved in the overlay schema for a future slice; not editable here and has no backend effect yet. No token input is available here.</p>
        <label for=\"network-cloudflared-enable\">Enable tunnel</label>
        <input id=\"network-cloudflared-enable\" disabled placeholder=\"(not yet active)\" />
        <label for=\"network-cloudflared-tunnel-name\">Tunnel name</label>
        <input id=\"network-cloudflared-tunnel-name\" disabled placeholder=\"(not yet active)\" />
        <label for=\"network-cloudflared-token-secret\">Token secret request</label>
        <input id=\"network-cloudflared-token-secret\" disabled placeholder=\"(not yet active)\" />
      </fieldset>
      <button id=\"save-network-btn\" onclick=\"saveNetwork()\">Save network overlay</button>
      <div id=\"network-save-status\"></div>
      <pre id=\"network-result\" class=\"hidden\"></pre>
    </section>
    <section class=\"card\">
      <h2>SSH Keys</h2>
      <select id=\"ssh-user\"><option value=\"root\">root</option><option value=\"tanmay\">tanmay</option></select>
      <textarea id=\"ssh-key\" rows=\"4\" placeholder=\"ssh-ed25519 AAAA... comment\"></textarea>
      <button onclick=\"addKey()\">Add SSH key</button>
      <pre id=\"ssh-result\"></pre>
      <div id=\"ssh-list\"></div>
    </section>
    <section class=\"card\">
      <h2>Services</h2>
      <p class=\"muted small\">Published endpoints grouped by type and access policy.</p>
      <div id=\"services\">Loading…</div>
    </section>
    <section class=\"card\">
      <h2>Secrets</h2>
      <p class=\"muted small\">Pending and fulfilled secret requests. Values are write-only and never shown back.</p>
      <select id=\"secret-name\"></select>
      <textarea id=\"secret-value\" rows=\"4\" placeholder=\"secret value\"></textarea>
      <button onclick=\"fulfillSecret()\">Fulfill secret</button>
      <pre id=\"secret-result\"></pre>
      <div id=\"secrets\">Loading…</div>
    </section>
    <section class=\"card\">
      <h2>Deployd</h2>
      <button onclick=\"deploy()\">Deploy current repo</button>
      <pre id=\"deploy-result\"></pre>
    </section>
  </div>
  <script>
    async function getJson(path) {{
      const r = await fetch(path);
      return await r.json();
    }}
    async function postJson(path, payload) {{
      const r = await fetch(path, {{ method: 'POST', headers: {{'Content-Type': 'application/json'}}, body: JSON.stringify(payload) }});
      return await r.json();
    }}
    function escapeHtml(value) {{
      return String(value)
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
    }}
    async function refresh() {{
      const status = await getJson('/api/status');
      document.getElementById('status').textContent = JSON.stringify(status, null, 2);
      const managed = await getJson('/api/user-managed');
      renderKeys(managed.ssh || {{}});
      const network = await getJson('/api/config/network');
      populateNetwork(network);
      const services = await getJson('/api/services');
      renderServices(services);
      const secrets = await getJson('/api/secrets/inventory');
      renderSecrets(secrets);
    }}
    function renderKeys(ssh) {{
      const root = document.getElementById('ssh-list');
      let html = '';
      for (const [user, cfg] of Object.entries(ssh)) {{
        html += `<h3>${{escapeHtml(user)}}</h3><ul>` + (cfg.authorizedKeys || []).map(k => `<li>${{escapeHtml(k)}}</li>`).join('') + '</ul>';
      }}
      root.innerHTML = html;
    }}
    function accessBadgeClass(access) {{
      if (access === 'public') return 'access-badge access-public';
      if (access === 'lan+vpn') return 'access-badge access-lan-vpn';
      return 'access-badge access-lan';
    }}
    function renderServices(payload) {{
      const root = document.getElementById('services');
      const services = payload.services || [];
      const byKind = payload.byKind || {{
        service: services.filter(item => item.kind === 'service'),
        app: services.filter(item => item.kind === 'app'),
      }};
      const summary = payload.summary || {{
        total: services.length,
        services: byKind.service.length,
        apps: byKind.app.length,
        public: services.filter(item => item.access === 'public').length,
        lanVpn: services.filter(item => item.access === 'lan+vpn').length,
        lan: services.filter(item => item.access === 'lan').length,
        websockets: services.filter(item => item.websockets).length,
      }};

      if (!services.length) {{
        root.innerHTML = '<p class="muted">No published services.</p>';
        return;
      }}

      const chips = [
        `Total: ${{summary.total}}`,
        `Services: ${{summary.services}}`,
        `Apps: ${{summary.apps}}`,
        `Public: ${{summary.public}}`,
        `LAN+VPN: ${{summary.lanVpn}}`,
        `LAN: ${{summary.lan}}`,
        `WebSockets: ${{summary.websockets}}`,
      ].map(text => `<span class="summary-chip">${{escapeHtml(text)}}</span>`).join('');

      const renderGroup = (title, entries) => {{
        if (!entries.length) return '';
        return `<div class="service-group"><h3>${{escapeHtml(title)}}</h3><ul class="service-list">${{entries.map(item => `
          <li class="service-item">
            <div><strong>${{escapeHtml(item.host)}}</strong></div>
            <div class="muted">${{escapeHtml(item.upstream)}}</div>
            <div class="service-meta">
              <span class="${{accessBadgeClass(item.access)}}">${{escapeHtml(item.access)}}</span>
              <span class="summary-chip">kind: ${{escapeHtml(item.kind)}}</span>
              <span class="summary-chip">websockets: ${{item.websockets ? 'yes' : 'no'}}</span>
            </div>
          </li>`).join('')}}</ul></div>`;
      }};

      root.innerHTML = `
        <div class="summary-grid">${{chips}}</div>
        ${{renderGroup('Core / packaged services', byKind.service || [])}}
        ${{renderGroup('Apps / custom endpoints', byKind.app || [])}}
      `;
    }}
    function renderSecrets(payload) {{
      const root = document.getElementById('secrets');
      const select = document.getElementById('secret-name');
      const inventory = payload.inventory || {{}};
      const items = payload.items || Object.entries(inventory).map(([name, item]) => ({{ name, ...item }}));
      const summary = payload.summary || {{
        total: items.length,
        pending: items.filter(item => !item.exists).length,
        present: items.filter(item => item.exists).length,
      }};
      select.innerHTML = items.map(item => {{
        const status = item.exists ? 'present' : 'pending';
        return `<option value="${{escapeHtml(item.name)}}">${{escapeHtml(item.name)}} [${{escapeHtml(status)}}]</option>`;
      }}).join('');
      if (!items.length) {{
        root.innerHTML = '<p class="muted">No secret requests.</p>';
        return;
      }}

      const chips = [
        `Total: ${{summary.total}}`,
        `Pending: ${{summary.pending}}`,
        `Present: ${{summary.present}}`,
      ].map(text => `<span class="summary-chip">${{escapeHtml(text)}}</span>`).join('');

      const renderGroup = (title, entries) => {{
        if (!entries.length) return '';
        return `<div class="service-group"><h3>${{escapeHtml(title)}}</h3><ul class="service-list">${{entries.map(item => {{
          const app = item.app ? `<span class="summary-chip">app: ${{escapeHtml(item.app)}}</span>` : '';
          const owner = item.requestedBy ? `<span class="summary-chip">requestedBy: ${{escapeHtml(item.requestedBy)}}</span>` : '';
          const desc = item.description ? `<div class="muted">${{escapeHtml(item.description)}}</div>` : '';
          return `<li class="service-item">
            <div><strong>${{escapeHtml(item.name)}}</strong></div>
            ${{desc}}
            <div class="service-meta">
              <span class="summary-chip">status: ${{item.exists ? 'present' : 'pending'}}</span>
              ${{app}}
              ${{owner}}
            </div>
          </li>`;
        }}).join('')}}</ul></div>`;
      }};

      const pendingItems = items.filter(item => !item.exists);
      const presentItems = items.filter(item => item.exists);
      root.innerHTML = `
        <div class="summary-grid">${{chips}}</div>
        ${{renderGroup('Pending requests', pendingItems)}}
        ${{renderGroup('Present secrets', presentItems)}}
      `;
    }}
    async function fulfillSecret() {{
      const payload = await postJson('/api/secrets/fulfill', {{ secretName: document.getElementById('secret-name').value, value: document.getElementById('secret-value').value }});
      document.getElementById('secret-result').textContent = JSON.stringify(payload, null, 2);
      document.getElementById('secret-value').value = '';
      await refresh();
    }}
    function parseNullableString(value) {{
      const trimmed = String(value || '').trim();
      return trimmed === '' ? null : trimmed;
    }}
    function parseNullableBool(value) {{
      if (value === '') return null;
      return value === 'true';
    }}
    function parseDnsUpstreams(value) {{
      const items = String(value || '')
        .split(/[\n,]/)
        .map(item => item.trim())
        .filter(Boolean);
      return items.length ? items : null;
    }}
    function populateNetwork(payload) {{
      const network = payload.network || {{}};
      document.getElementById('network-domain').value = (network.domain && network.domain.base) || payload.effectiveDomain || '';
      document.getElementById('network-acme-email').value = (network.acme && network.acme.email) || '';
      document.getElementById('network-dns-upstreams').value = ((network.dns && network.dns.upstreamServers) || []).join('\n');
      document.getElementById('network-cloudflare-zone').value = (network.cloudflare && network.cloudflare.zone) || '';
      document.getElementById('network-cloudflare-address').value = (network.cloudflare && network.cloudflare.publicDnsAddress) || '';
      const proxied = network.cloudflare ? network.cloudflare.publicProxied : null;
      document.getElementById('network-cloudflare-proxied').value = proxied === null || proxied === undefined ? '' : String(proxied);
    }}
    async function saveNetwork() {{
      const btn = document.getElementById('save-network-btn');
      const statusDiv = document.getElementById('network-save-status');
      const resultPre = document.getElementById('network-result');
      btn.disabled = true;
      btn.textContent = 'Saving…';
      statusDiv.className = '';
      statusDiv.textContent = '';
      resultPre.classList.add('hidden');
      try {{
        const payload = await postJson('/api/config/network', {{
          domain: {{ base: parseNullableString(document.getElementById('network-domain').value) }},
          acme: {{ email: parseNullableString(document.getElementById('network-acme-email').value) }},
          dns: {{ upstreamServers: parseDnsUpstreams(document.getElementById('network-dns-upstreams').value) }},
          cloudflare: {{
            zone: parseNullableString(document.getElementById('network-cloudflare-zone').value),
            publicDnsAddress: parseNullableString(document.getElementById('network-cloudflare-address').value),
            publicProxied: parseNullableBool(document.getElementById('network-cloudflare-proxied').value),
          }},
        }});
        if (payload.ok) {{
          statusDiv.className = 'status-ok';
          statusDiv.textContent = 'Overlay saved. Deploy through deployd to apply.';
          await refresh();
        }} else {{
          statusDiv.className = 'status-err';
          statusDiv.textContent = 'Error: ' + (payload.error || 'unknown error');
          resultPre.textContent = JSON.stringify(payload, null, 2);
          resultPre.classList.remove('hidden');
        }}
      }} catch (e) {{
        statusDiv.className = 'status-err';
        statusDiv.textContent = 'Request failed: ' + e.message;
      }} finally {{
        btn.disabled = false;
        btn.textContent = 'Save network overlay';
      }}
    }}
    async function addKey() {{
      const payload = await postJson('/api/config/ssh-key/add', {{ user: document.getElementById('ssh-user').value, publicKey: document.getElementById('ssh-key').value }});
      document.getElementById('ssh-result').textContent = JSON.stringify(payload, null, 2);
      document.getElementById('ssh-key').value = '';
      await refresh();
    }}
    async function deploy() {{
      const payload = await postJson('/api/deployd/deploy', {{}});
      document.getElementById('deploy-result').textContent = JSON.stringify(payload, null, 2);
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

    def _require_scope(self, scope):
        cfg = self._config()
        tokens = cfg.get("authTokens", {})
        if not tokens:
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
