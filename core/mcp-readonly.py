#!/usr/bin/env python3
import argparse
import json
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PROTOCOL_VERSION = "2024-11-05"
MAX_REQUEST_BYTES = 1024 * 1024
SUPPORTED_TOOLS = [
    "get_status",
    "list_services",
    "list_secret_requests",
    "get_deployd_status",
    "get_deployd_health",
    "get_service_logs",
]
STATUS_FILTERS = {"all", "pending", "present"}
MAX_SERVICE_LOG_LINES = 200


TOOL_DEFS = {
    "get_status": {
        "name": "get_status",
        "description": "Get homelab control-plane status summary.",
        "inputSchema": {"type": "object", "properties": {}, "additionalProperties": False},
    },
    "list_services": {
        "name": "list_services",
        "description": "List published services and apps exposed by the homelab control plane.",
        "inputSchema": {"type": "object", "properties": {}, "additionalProperties": False},
    },
    "list_secret_requests": {
        "name": "list_secret_requests",
        "description": "List redacted secret request metadata from the homelab control plane.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "status": {
                    "type": "string",
                    "enum": ["all", "pending", "present"],
                    "description": "Filter secret requests by fulfillment status.",
                }
            },
            "additionalProperties": False,
        },
    },
    "get_deployd_status": {
        "name": "get_deployd_status",
        "description": "Get raw deployd status via the control-plane facade.",
        "inputSchema": {"type": "object", "properties": {}, "additionalProperties": False},
    },
    "get_deployd_health": {
        "name": "get_deployd_health",
        "description": "Get raw deployd healthcheck data via the control-plane facade.",
        "inputSchema": {"type": "object", "properties": {}, "additionalProperties": False},
    },
    "get_service_logs": {
        "name": "get_service_logs",
        "description": "Get bounded logs for an approved published homelab service host.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "host": {
                    "type": "string",
                    "description": "Published host to fetch logs for.",
                },
                "lines": {
                    "type": "integer",
                    "minimum": 1,
                    "maximum": 200,
                    "description": "Maximum number of recent log lines to return.",
                },
            },
            "required": ["host"],
            "additionalProperties": False,
        },
    },
}


def load_json(path):
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def read_control_plane_token(path):
    if not path:
        return None, None
    try:
        with open(path, "r", encoding="utf-8") as f:
            token = f.read().strip()
    except OSError:
        return None, {"ok": False, "error": "control-plane token unavailable"}
    if not token:
        return None, {"ok": False, "error": "control-plane token unavailable"}
    return token, None


def mcp_text(payload):
    return json.dumps(payload, sort_keys=True)


def mcp_tool_result(payload, is_error=False):
    return {
        "content": [{"type": "text", "text": mcp_text(payload)}],
        "structuredContent": payload,
        "isError": bool(is_error),
    }


def sanitize_json_error(status=None, message=None, required_scope=None):
    payload = {"ok": False, "error": message or "control-plane request failed"}
    if status is not None:
        payload["backendStatus"] = status
    if required_scope:
        payload["requiredScope"] = required_scope
    return payload


def fetch_control_plane_json(cfg, path):
    token, token_error = read_control_plane_token(cfg.get("controlPlaneTokenFile"))
    if token_error:
        return None, token_error
    headers = {"Accept": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    url = cfg["controlPlaneBaseUrl"].rstrip("/") + path
    request = urllib.request.Request(url, headers=headers, method="GET")
    try:
        with urllib.request.urlopen(request, timeout=5) as response:
            body = response.read().decode("utf-8", errors="replace")
            try:
                payload = json.loads(body)
            except json.JSONDecodeError:
                return None, {"ok": False, "error": "control-plane returned invalid JSON"}
            return payload, None
    except urllib.error.HTTPError as e:
        try:
            body = e.read().decode("utf-8", errors="replace")
            payload = json.loads(body)
            message = payload.get("error") if isinstance(payload, dict) else None
            required_scope = payload.get("requiredScope") if isinstance(payload, dict) else None
            return None, sanitize_json_error(status=e.code, message=message, required_scope=required_scope)
        except (OSError, json.JSONDecodeError):
            return None, sanitize_json_error(status=e.code)
    except urllib.error.URLError:
        return None, {"ok": False, "error": "control-plane unavailable"}
    except TimeoutError:
        return None, {"ok": False, "error": "control-plane unavailable"}


def tool_get_status(cfg, args):
    payload, error = fetch_control_plane_json(cfg, "/api/status")
    if error:
        return mcp_tool_result(error, is_error=True)
    allowed = [
        "ok",
        "hostname",
        "domain",
        "version",
        "deploydEnabled",
        "serviceCount",
        "dnsRecordCount",
        "secretRequestCount",
        "pendingSecretCount",
    ]
    result = {key: payload.get(key) for key in allowed if key in payload}
    result.setdefault("ok", bool(payload.get("ok", True)))
    return mcp_tool_result(result)


def tool_list_services(cfg, args):
    payload, error = fetch_control_plane_json(cfg, "/api/services")
    if error:
        return mcp_tool_result(error, is_error=True)
    services = []
    for item in payload.get("services", []):
        service = {
            "kind": item.get("kind"),
            "host": item.get("host"),
            "access": item.get("access"),
            "websockets": bool(item.get("websockets", False)),
        }
        if not cfg.get("redactUpstreams", False):
            service["upstream"] = item.get("upstream")
        services.append(service)
    result = {
        "ok": bool(payload.get("ok", True)),
        "summary": payload.get("summary") or {},
        "services": services,
    }
    return mcp_tool_result(result)


def normalize_secret_items(payload):
    if isinstance(payload.get("items"), list):
        source_items = payload["items"]
    else:
        source_items = [
            {"name": name, **item}
            for name, item in sorted((payload.get("inventory") or {}).items(), key=lambda kv: kv[0])
        ]
    items = []
    for item in source_items:
        items.append(
            {
                "name": item.get("name"),
                "app": item.get("app"),
                "requestedBy": item.get("requestedBy"),
                "description": item.get("description"),
                "exists": bool(item.get("exists", False)),
            }
        )
    return items


def tool_list_secret_requests(cfg, args):
    status_filter = (args or {}).get("status", "all")
    if status_filter not in STATUS_FILTERS:
        return mcp_tool_result({"ok": False, "error": "invalid status filter"}, is_error=True)
    payload, error = fetch_control_plane_json(cfg, "/api/secrets/inventory")
    if error:
        return mcp_tool_result(error, is_error=True)
    items = normalize_secret_items(payload)
    if status_filter == "pending":
        items = [item for item in items if not item["exists"]]
    elif status_filter == "present":
        items = [item for item in items if item["exists"]]
    summary = {
        "total": len(items),
        "pending": sum(1 for item in items if not item["exists"]),
        "present": sum(1 for item in items if item["exists"]),
    }
    result = {
        "ok": bool(payload.get("ok", True)),
        "summary": summary,
        "items": items,
    }
    return mcp_tool_result(result)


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


def tool_get_deployd_status(cfg, args):
    payload, error = fetch_control_plane_json(cfg, "/api/deployd/status")
    if error:
        return mcp_tool_result(error, is_error=True)
    status, deployment_id = normalize_deployd_status(payload)
    result = {
        "ok": bool(payload.get("ok", True)),
        "status": status,
        "deploymentId": deployment_id,
        "result": payload,
    }
    return mcp_tool_result(result)


def tool_get_deployd_health(cfg, args):
    payload, error = fetch_control_plane_json(cfg, "/api/deployd/health")
    if error:
        return mcp_tool_result(error, is_error=True)
    result = {
        "ok": bool(payload.get("ok", True)),
        "result": payload,
    }
    return mcp_tool_result(result)


def tool_get_service_logs(cfg, args):
    host = (args or {}).get("host")
    if not isinstance(host, str) or not host.strip():
        return mcp_tool_result({"ok": False, "error": "host is required"}, is_error=True)
    raw_lines = (args or {}).get("lines", 50)
    if not isinstance(raw_lines, int):
        return mcp_tool_result({"ok": False, "error": "lines must be an integer"}, is_error=True)
    lines = raw_lines
    if lines < 1:
        lines = 1
    if lines > MAX_SERVICE_LOG_LINES:
        lines = MAX_SERVICE_LOG_LINES
    query = urllib.parse.urlencode({"host": host.strip(), "lines": lines})
    payload, error = fetch_control_plane_json(cfg, f"/api/logs/service?{query}")
    if error:
        return mcp_tool_result(error, is_error=True)
    result = {
        "ok": bool(payload.get("ok", True)),
        "host": payload.get("host"),
        "kind": payload.get("kind"),
        "access": payload.get("access"),
        "lines": payload.get("lines", lines),
        "text": payload.get("text") or "",
    }
    if payload.get("error"):
        result["error"] = payload.get("error")
    return mcp_tool_result(result, is_error=not result["ok"])


TOOL_HANDLERS = {
    "get_status": tool_get_status,
    "list_services": tool_list_services,
    "list_secret_requests": tool_list_secret_requests,
    "get_deployd_status": tool_get_deployd_status,
    "get_deployd_health": tool_get_deployd_health,
    "get_service_logs": tool_get_service_logs,
}


class ReusableThreadingHTTPServer(ThreadingHTTPServer):
    allow_reuse_address = True


class Handler(BaseHTTPRequestHandler):
    server_version = "homelab-mcp-readonly/0.1"

    def log_message(self, format, *args):
        return

    def _config(self):
        return self.server.runtime_config

    def _send(self, status, payload):
        data = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def _jsonrpc_ok(self, req_id, result):
        self._send(200, {"jsonrpc": "2.0", "id": req_id, "result": result})

    def _jsonrpc_error(self, req_id, code, message):
        self._send(200, {"jsonrpc": "2.0", "id": req_id, "error": {"code": code, "message": message}})

    def _read_json(self):
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            return None, "invalid json"
        if length < 0 or length > MAX_REQUEST_BYTES:
            return None, "request body too large"
        raw = self.rfile.read(length)
        try:
            return json.loads(raw.decode("utf-8")), None
        except json.JSONDecodeError:
            return None, "invalid json"

    def do_GET(self):
        if self.path == "/health":
            self._send(200, {"ok": True, "service": "homelab-mcp-readonly"})
            return
        self._send(404, {"ok": False, "error": "not found"})

    def do_POST(self):
        if self.path != "/mcp":
            self._send(404, {"ok": False, "error": "not found"})
            return
        body, read_error = self._read_json()
        if read_error is not None or not isinstance(body, dict):
            self._send(400, {"ok": False, "error": read_error or "invalid json"})
            return
        req_id = body.get("id")
        if body.get("jsonrpc") != "2.0":
            self._jsonrpc_error(req_id, -32600, "invalid request")
            return
        method = body.get("method")
        params = body.get("params") or {}
        if method == "initialize":
            self._jsonrpc_ok(
                req_id,
                {
                    "protocolVersion": PROTOCOL_VERSION,
                    "serverInfo": {"name": "homelab-mcp-readonly", "version": "0.1"},
                    "capabilities": {"tools": {}},
                },
            )
            return
        if method == "ping":
            self._jsonrpc_ok(req_id, {})
            return
        if method == "tools/list":
            cfg = self._config()
            tools = [TOOL_DEFS[name] for name in cfg.get("allowedTools", []) if name in TOOL_DEFS]
            self._jsonrpc_ok(req_id, {"tools": tools})
            return
        if method == "tools/call":
            if not isinstance(params, dict):
                self._jsonrpc_error(req_id, -32602, "invalid params")
                return
            name = params.get("name")
            arguments = params.get("arguments")
            if arguments is None:
                arguments = {}
            elif not isinstance(arguments, dict):
                self._jsonrpc_error(req_id, -32602, "invalid params")
                return
            if name not in self._config().get("allowedTools", []):
                self._jsonrpc_ok(req_id, mcp_tool_result({"ok": False, "error": "unsupported tool"}, is_error=True))
                return
            handler = TOOL_HANDLERS.get(name)
            if handler is None:
                self._jsonrpc_ok(req_id, mcp_tool_result({"ok": False, "error": "unsupported tool"}, is_error=True))
                return
            self._jsonrpc_ok(req_id, handler(self._config(), arguments))
            return
        self._jsonrpc_error(req_id, -32601, "method not found")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", required=True)
    args = parser.parse_args()
    runtime_config = load_json(args.config)
    runtime_config.setdefault("allowedTools", SUPPORTED_TOOLS)
    runtime_config["allowedTools"] = [name for name in runtime_config["allowedTools"] if name in SUPPORTED_TOOLS]
    server = ReusableThreadingHTTPServer((runtime_config["bindAddress"], int(runtime_config["port"])), Handler)
    server.runtime_config = runtime_config
    server.serve_forever()


if __name__ == "__main__":
    main()
