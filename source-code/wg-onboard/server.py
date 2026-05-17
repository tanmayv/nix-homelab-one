"""WireGuard peer onboarding web service.

Reads/writes ``homelab/wireguard-peers.json`` in the checked-out flake on
dawnstar. Adding a peer here lands in the JSON; the user then runs
``switch-vps`` to roll it out to the VPS hub.
"""

from __future__ import annotations

import asyncio
import base64
import fcntl
import io
import ipaddress
import json
import os
import re
import socket
import subprocess
import sys
import tempfile
from contextlib import contextmanager
from html import escape
from pathlib import Path
from typing import Any

import qrcode
from aiohttp import web

PEERS_FILE = Path(os.environ["PEERS_FILE"])
VPS_ENDPOINT_HOST = os.environ.get("VPS_ENDPOINT_HOST", "vps.mundus.in")
VPS_ENDPOINT_PORT = int(os.environ.get("VPS_ENDPOINT_PORT", "51820"))
LISTEN_HOST = os.environ.get("LISTEN_HOST", "127.0.0.1")
LISTEN_PORT = int(os.environ.get("LISTEN_PORT", "8096"))
SERVER_PUBLIC_KEY = os.environ["SERVER_PUBLIC_KEY"]
VPN_CIDR = ipaddress.ip_network(os.environ.get("VPN_CIDR", "10.80.0.0/24"))
SERVER_VPN_IP = ipaddress.ip_address(
    os.environ.get("SERVER_VPN_IP", str(next(VPN_CIDR.hosts())))
)
HOMELAB_LAN_CIDR = os.environ.get("HOMELAB_LAN_CIDR", "10.27.0.0/24")
UPSTREAM_LAN_CIDR = os.environ.get("UPSTREAM_LAN_CIDR", "192.168.0.0/24")
DNS_SERVER = os.environ.get("DNS_SERVER", "10.27.0.1")

NAME_RE = re.compile(r"^[a-z0-9][a-z0-9-]{0,30}[a-z0-9]$")


@contextmanager
def _locked_peers():
    PEERS_FILE.parent.mkdir(parents=True, exist_ok=True)
    if not PEERS_FILE.exists():
        PEERS_FILE.write_text('{"peers": []}\n')
    with PEERS_FILE.open("r+", encoding="utf-8") as fh:
        fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
        try:
            fh.seek(0)
            data = json.load(fh)
            yield data
            tmp = tempfile.NamedTemporaryFile(
                mode="w",
                encoding="utf-8",
                dir=str(PEERS_FILE.parent),
                prefix=".wireguard-peers.",
                suffix=".json.tmp",
                delete=False,
            )
            try:
                json.dump(data, tmp, indent=2, sort_keys=False)
                tmp.write("\n")
                tmp.flush()
                os.fsync(tmp.fileno())
                tmp.close()
                os.replace(tmp.name, PEERS_FILE)
            except Exception:
                os.unlink(tmp.name)
                raise
        finally:
            fcntl.flock(fh.fileno(), fcntl.LOCK_UN)


def _load_peers() -> list[dict[str, Any]]:
    if not PEERS_FILE.exists():
        return []
    return json.loads(PEERS_FILE.read_text(encoding="utf-8")).get("peers", [])


def _next_free_ip(peers: list[dict[str, Any]]) -> ipaddress.IPv4Address:
    used = {SERVER_VPN_IP}
    for p in peers:
        for cidr in p.get("allowedIPs", []):
            try:
                net = ipaddress.ip_network(cidr, strict=False)
            except ValueError:
                continue
            if net.prefixlen == 32 and net.network_address in VPN_CIDR:
                used.add(net.network_address)
    for host in VPN_CIDR.hosts():
        if host not in used:
            return host
    raise web.HTTPConflict(reason="WireGuard VPN /24 is full")


def _generate_keypair() -> tuple[str, str]:
    priv = subprocess.run(
        ["wg", "genkey"], capture_output=True, check=True, text=True
    ).stdout.strip()
    pub = subprocess.run(
        ["wg", "pubkey"], input=priv, capture_output=True, check=True, text=True
    ).stdout.strip()
    return priv, pub


def _resolve_endpoint() -> str:
    try:
        info = socket.getaddrinfo(
            VPS_ENDPOINT_HOST, VPS_ENDPOINT_PORT, family=socket.AF_INET
        )
        ip = info[0][4][0]
        return f"{ip}:{VPS_ENDPOINT_PORT}"
    except socket.gaierror:
        return f"{VPS_ENDPOINT_HOST}:{VPS_ENDPOINT_PORT}"


def _client_allowed_ips(mode: str) -> str:
    if mode == "full-tunnel":
        return "0.0.0.0/0, ::/0"
    return ", ".join(
        [
            str(VPN_CIDR),
            HOMELAB_LAN_CIDR,
            UPSTREAM_LAN_CIDR,
        ]
    )


def _build_client_config(
    *,
    private_key: str,
    address: ipaddress.IPv4Address,
    mode: str,
    endpoint: str,
    persistent_keepalive: int | None,
) -> str:
    lines = [
        "[Interface]",
        f"PrivateKey = {private_key}",
        f"Address = {address}/24",
        f"DNS = {DNS_SERVER}",
        "",
        "[Peer]",
        f"PublicKey = {SERVER_PUBLIC_KEY}",
        f"AllowedIPs = {_client_allowed_ips(mode)}",
        f"Endpoint = {endpoint}",
    ]
    if persistent_keepalive:
        lines.append(f"PersistentKeepalive = {persistent_keepalive}")
    return "\n".join(lines) + "\n"


def _qr_png_data_uri(text: str) -> str:
    img = qrcode.make(text, box_size=6, border=2)
    buf = io.BytesIO()
    img.save(buf, format="PNG")
    return "data:image/png;base64," + base64.b64encode(buf.getvalue()).decode("ascii")


PAGE_CSS = """
body { font-family: -apple-system, system-ui, sans-serif; max-width: 760px; margin: 2em auto; padding: 0 1em; color: #222; }
h1 { font-size: 1.4em; }
table { border-collapse: collapse; width: 100%; margin-bottom: 1.5em; }
th, td { text-align: left; padding: 0.4em 0.6em; border-bottom: 1px solid #eee; font-size: 0.95em; }
th { background: #fafafa; }
code { font-family: ui-monospace, SFMono-Regular, monospace; font-size: 0.85em; background: #f5f5f5; padding: 0.1em 0.3em; border-radius: 3px; }
form.inline { display: inline; }
button { font: inherit; padding: 0.4em 0.9em; border: 1px solid #888; background: #fafafa; border-radius: 4px; cursor: pointer; }
button.danger { color: #a00; }
form.add { display: grid; grid-template-columns: max-content 1fr; gap: 0.6em 1em; align-items: center; max-width: 480px; margin-bottom: 1em; }
form.add label { font-weight: 600; }
input[type=text], select { padding: 0.4em; border: 1px solid #ccc; border-radius: 4px; }
.banner { background: #fff8d8; border: 1px solid #e6d68a; padding: 0.8em 1em; border-radius: 4px; margin-bottom: 1.5em; }
.result-config { white-space: pre; background: #111; color: #eee; padding: 1em; border-radius: 4px; font-family: ui-monospace, monospace; font-size: 0.85em; overflow-x: auto; }
.qr { display: block; margin: 1em 0; max-width: 320px; }
.warn { color: #a00; font-weight: 600; }
.actions { display: flex; gap: 0.6em; margin: 0.8em 0; flex-wrap: wrap; }
.actions a, .actions button { font: inherit; padding: 0.4em 0.9em; border: 1px solid #888; background: #fafafa; border-radius: 4px; cursor: pointer; text-decoration: none; color: inherit; }
"""


def _render_index(peers: list[dict[str, Any]], message: str | None = None) -> str:
    rows = []
    for p in peers:
        name = escape(p["name"])
        ips = ", ".join(escape(x) for x in p.get("allowedIPs", []))
        keepalive = p.get("persistentKeepalive")
        keep_disp = escape(str(keepalive)) if keepalive else "—"
        protected = p.get("protected", False)
        if protected:
            action = "<em>protected</em>"
        else:
            action = (
                f'<form class="inline" method="post" action="/peers/{name}/delete" '
                f'onsubmit="return confirm(\'Remove peer {name}? '
                "This won't take effect until you re-run switch-vps.\');\">"
                f'<button class="danger" type="submit">Delete</button></form>'
            )
        rows.append(
            f"<tr><td><code>{name}</code></td><td><code>{ips}</code></td>"
            f"<td>{keep_disp}</td><td>{action}</td></tr>"
        )
    msg_html = f'<div class="banner">{message}</div>' if message else ""
    next_ip = _next_free_ip(peers)
    return f"""<!doctype html>
<html><head><meta charset=utf-8><title>WireGuard onboarding</title>
<style>{PAGE_CSS}</style></head><body>
<h1>WireGuard peer onboarding</h1>
<p>VPS hub endpoint: <code>{escape(_resolve_endpoint())}</code> · server pubkey: <code>{escape(SERVER_PUBLIC_KEY)}</code></p>
<p class=warn>Changes here only land on the VPS after you run <code>switch-vps</code>.</p>
{msg_html}
<table>
<thead><tr><th>Name</th><th>Allowed IPs</th><th>Keepalive</th><th></th></tr></thead>
<tbody>
{''.join(rows) or '<tr><td colspan=4><em>No peers yet.</em></td></tr>'}
</tbody></table>

<h2>Add device</h2>
<form class="add" method="post" action="/peers">
  <label for=name>Name</label>
  <input id=name name=name type=text required pattern="[a-z0-9][a-z0-9-]{{0,30}}[a-z0-9]"
         placeholder="iphone-tanmay" />
  <label for=mode>Routing</label>
  <select id=mode name=mode>
    <option value="homelab" selected>Homelab only ({escape(str(VPN_CIDR))}, {escape(HOMELAB_LAN_CIDR)}, {escape(UPSTREAM_LAN_CIDR)})</option>
    <option value="full-tunnel">Full tunnel (route all traffic via VPS)</option>
  </select>
  <label for=keepalive>Keepalive</label>
  <select id=keepalive name=keepalive>
    <option value="25" selected>25s (mobile / behind NAT)</option>
    <option value="0">Off</option>
  </select>
  <div></div>
  <div><button type=submit>Generate config (next IP: <code>{next_ip}</code>)</button></div>
</form>
</body></html>
"""


def _render_result(
    *,
    peer_name: str,
    address: ipaddress.IPv4Address,
    public_key: str,
    private_key: str,
    config: str,
) -> str:
    qr_uri = _qr_png_data_uri(config)
    config_b64 = base64.b64encode(config.encode("utf-8")).decode("ascii")
    download_uri = f"data:application/x-wireguard-config;base64,{config_b64}"
    filename = f"{peer_name}.conf"
    return f"""<!doctype html>
<html><head><meta charset=utf-8><title>Peer {escape(peer_name)} created</title>
<style>{PAGE_CSS}</style></head><body>
<h1>Peer <code>{escape(peer_name)}</code> created</h1>
<p>Assigned IP: <code>{address}</code> · public key: <code>{escape(public_key)}</code></p>
<p class=warn>This is the only time the private key is shown — save the config or scan the QR now.</p>
<p>Run <code>switch-vps</code> to publish the peer to the VPS hub.</p>

<div class=actions>
  <a href="{download_uri}" download="{escape(filename)}">Download {escape(filename)}</a>
  <button type=button onclick="navigator.clipboard.writeText(document.getElementById('cfg').textContent)">Copy config</button>
</div>

<img class=qr src="{qr_uri}" alt="WireGuard config QR" />

<pre id=cfg class=result-config>{escape(config)}</pre>

<p><a href="/">&larr; Back to peer list</a></p>
</body></html>
"""


async def handle_index(_request: web.Request) -> web.Response:
    return web.Response(text=_render_index(_load_peers()), content_type="text/html")


async def handle_create_peer(request: web.Request) -> web.Response:
    form = await request.post()
    name = (form.get("name") or "").strip().lower()
    mode = form.get("mode") or "homelab"
    keepalive_raw = form.get("keepalive") or "25"

    if not NAME_RE.match(name):
        raise web.HTTPBadRequest(reason="Invalid peer name")
    if mode not in {"homelab", "full-tunnel"}:
        raise web.HTTPBadRequest(reason="Invalid routing mode")
    try:
        keepalive = int(keepalive_raw)
    except ValueError:
        raise web.HTTPBadRequest(reason="Invalid keepalive")
    persistent_keepalive: int | None = keepalive if keepalive > 0 else None

    private_key, public_key = _generate_keypair()
    endpoint = _resolve_endpoint()

    with _locked_peers() as data:
        peers = data.setdefault("peers", [])
        if any(p["name"] == name for p in peers):
            raise web.HTTPConflict(reason=f"Peer {name!r} already exists")
        if any(p["publicKey"] == public_key for p in peers):
            raise web.HTTPConflict(reason="Generated key collided; retry")
        assigned = _next_free_ip(peers)
        entry: dict[str, Any] = {
            "name": name,
            "publicKey": public_key,
            "allowedIPs": [f"{assigned}/32"],
            "persistentKeepalive": persistent_keepalive,
        }
        peers.append(entry)

    config = _build_client_config(
        private_key=private_key,
        address=assigned,
        mode=mode,
        endpoint=endpoint,
        persistent_keepalive=persistent_keepalive,
    )
    return web.Response(
        text=_render_result(
            peer_name=name,
            address=assigned,
            public_key=public_key,
            private_key=private_key,
            config=config,
        ),
        content_type="text/html",
    )


async def handle_delete_peer(request: web.Request) -> web.Response:
    name = request.match_info["name"]
    with _locked_peers() as data:
        peers = data.setdefault("peers", [])
        target = next((p for p in peers if p["name"] == name), None)
        if target is None:
            raise web.HTTPNotFound(reason=f"No peer named {name!r}")
        if target.get("protected"):
            raise web.HTTPForbidden(reason=f"Peer {name!r} is protected")
        data["peers"] = [p for p in peers if p["name"] != name]
    raise web.HTTPSeeOther(location="/")


async def handle_health(_request: web.Request) -> web.Response:
    return web.Response(text="ok\n")


def build_app() -> web.Application:
    app = web.Application()
    app.router.add_get("/", handle_index)
    app.router.add_get("/healthz", handle_health)
    app.router.add_post("/peers", handle_create_peer)
    app.router.add_post("/peers/{name}/delete", handle_delete_peer)
    return app


def main() -> None:
    print(
        f"wg-onboard: serving on {LISTEN_HOST}:{LISTEN_PORT}, "
        f"peers file {PEERS_FILE}",
        file=sys.stderr,
        flush=True,
    )
    web.run_app(build_app(), host=LISTEN_HOST, port=LISTEN_PORT, print=None)


if __name__ == "__main__":
    main()
