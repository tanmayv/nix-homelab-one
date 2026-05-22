#!/usr/bin/env python3
import argparse
import json
import re
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PROTOCOL_VERSION = "2024-11-05"
MAX_REQUEST_BYTES = 1024 * 1024
IDENTIFIER_RE = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*$")
SUPPORTED_TOOLS = [
    "list_extension_sources",
    "list_extension_packs",
    "list_extension_requests",
    "get_extension_request",
    "propose_extension_instance",
    "validate_extension_instance",
    "request_extension_deploy",
    "approve_extension_request",
    "confirm_extension_deploy",
    "rollback_extension_deploy",
]

TOOL_DEFS = {
    "list_extension_sources": {
        "name": "list_extension_sources",
        "description": "List approved extension source IDs and pinned revisions for proposal planning.",
        "inputSchema": {"type": "object", "properties": {}, "additionalProperties": False},
    },
    "list_extension_packs": {
        "name": "list_extension_packs",
        "description": "List approved extension packs and sanitized planning metadata.",
        "inputSchema": {"type": "object", "properties": {}, "additionalProperties": False},
    },
    "list_extension_requests": {
        "name": "list_extension_requests",
        "description": "List extension proposal/request summaries.",
        "inputSchema": {"type": "object", "properties": {}, "additionalProperties": False},
    },
    "get_extension_request": {
        "name": "get_extension_request",
        "description": "Get one sanitized extension request.",
        "inputSchema": {
            "type": "object",
            "properties": {"requestId": {"type": "string"}},
            "required": ["requestId"],
            "additionalProperties": False,
        },
    },
    "propose_extension_instance": {
        "name": "propose_extension_instance",
        "description": "Create or update a bounded extension instance proposal via the control plane. Does not deploy.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "apiVersion": {"type": "string"},
                "kind": {"type": "string"},
                "requestId": {"type": "string"},
                "mode": {"type": "string", "enum": ["canary"]},
                "enabled": {"type": "boolean"},
                "targetHost": {"type": "string"},
                "sourceId": {"type": "string"},
                "revision": {"type": "string"},
                "packId": {"type": "string"},
                "instanceId": {"type": "string"},
                "settings": {"type": "object"},
                "logicalSecrets": {"type": "object"},
                "publish": {"type": "object"},
                "operatorPolicy": {"type": "object"},
            },
            "required": ["apiVersion", "kind", "requestId", "mode", "enabled", "targetHost", "sourceId", "revision", "packId", "instanceId", "settings"],
            "additionalProperties": False,
        },
    },
    "validate_extension_instance": {
        "name": "validate_extension_instance",
        "description": "Validate an existing extension proposal via the control plane. Does not deploy.",
        "inputSchema": {
            "type": "object",
            "properties": {"requestId": {"type": "string"}},
            "required": ["requestId"],
            "additionalProperties": False,
        },
    },
    "request_extension_deploy": {
        "name": "request_extension_deploy",
        "description": "Request a deployd candidate for an already valid, fresh-approved extension request. No flake/host/path overrides are accepted.",
        "inputSchema": {
            "type": "object",
            "properties": {"requestId": {"type": "string"}},
            "required": ["requestId"],
            "additionalProperties": False,
        },
    },
    "approve_extension_request": {
        "name": "approve_extension_request",
        "description": "Approve a valid extension request by requestId. Operator/dev-only until auth/scopes land.",
        "inputSchema": {
            "type": "object",
            "properties": {"requestId": {"type": "string"}},
            "required": ["requestId"],
            "additionalProperties": False,
        },
    },
    "confirm_extension_deploy": {
        "name": "confirm_extension_deploy",
        "description": "Confirm an active deployd candidate for an extension request by requestId. No deploymentId override is accepted.",
        "inputSchema": {
            "type": "object",
            "properties": {"requestId": {"type": "string"}},
            "required": ["requestId"],
            "additionalProperties": False,
        },
    },
    "rollback_extension_deploy": {
        "name": "rollback_extension_deploy",
        "description": "Rollback an active deployd candidate for an extension request by requestId using a fixed MCP rollback reason. No deploymentId override is accepted.",
        "inputSchema": {
            "type": "object",
            "properties": {"requestId": {"type": "string"}},
            "required": ["requestId"],
            "additionalProperties": False,
        },
    },
}


def load_json(path):
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def mcp_text(payload):
    return json.dumps(payload, sort_keys=True)


def mcp_tool_result(payload, is_error=False):
    return {"content": [{"type": "text", "text": mcp_text(payload)}], "structuredContent": payload, "isError": bool(is_error)}


def sanitize_json_error(status=None, message=None, required_scope=None):
    payload = {"ok": False, "error": message or "control-plane request failed"}
    if status is not None:
        payload["backendStatus"] = status
    if required_scope:
        payload["requiredScope"] = required_scope
    return payload


def control_plane_json(cfg, method, path, body=None):
    headers = {"Accept": "application/json"}
    data = None
    if body is not None:
        headers["Content-Type"] = "application/json"
        data = json.dumps(body, sort_keys=True).encode("utf-8")
    url = cfg["controlPlaneBaseUrl"].rstrip("/") + path
    request = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(request, timeout=5) as response:
            return json.loads(response.read().decode("utf-8", errors="replace")), None
    except urllib.error.HTTPError as e:
        try:
            payload = json.loads(e.read().decode("utf-8", errors="replace"))
            if isinstance(payload, dict):
                return None, sanitize_json_error(e.code, payload.get("error"), payload.get("requiredScope"))
        except Exception:
            pass
        return None, sanitize_json_error(e.code)
    except (urllib.error.URLError, TimeoutError):
        return None, {"ok": False, "error": "control-plane unavailable"}
    except json.JSONDecodeError:
        return None, {"ok": False, "error": "control-plane returned invalid JSON"}


def normalize_sources(payload):
    items = []
    for item in payload.get("sources", []):
        if isinstance(item, dict):
            revisions = [rev for rev in item.get("approvedRevisions", []) if isinstance(rev, str)]
            items.append({"sourceId": item.get("sourceId"), "approvedRevisions": revisions, "approvedRevisionCount": len(revisions)})
    return items


def normalize_packs(payload):
    packs = []
    for item in payload.get("packs", []):
        if not isinstance(item, dict):
            continue
        secrets = []
        for secret in item.get("logicalSecrets", []):
            if isinstance(secret, dict):
                out = {"name": secret.get("name"), "required": bool(secret.get("required", False))}
                if isinstance(secret.get("description"), str):
                    out["description"] = secret.get("description")
                secrets.append(out)
        pub = item.get("publicationDefaults") if isinstance(item.get("publicationDefaults"), dict) else {}
        packs.append({
            "packId": item.get("packId"),
            "packVersion": item.get("packVersion"),
            "lane": item.get("lane"),
            "logicalSecrets": secrets,
            "publicationDefaults": {k: pub[k] for k in ["suggestedAccess", "requiresExplicitPublicApproval"] if k in pub and isinstance(pub[k], (str, bool))},
            "approvedSourceIds": [s for s in item.get("approvedSourceIds", []) if isinstance(s, str)],
            "allowedTargetHosts": [h for h in item.get("allowedTargetHosts", []) if isinstance(h, str)],
            "allowedAccess": [a for a in item.get("allowedAccess", []) if a in {"lan", "lan+vpn"}],
        })
    return packs


def normalize_summary(item):
    return {k: item.get(k) for k in ["requestId", "instanceId", "targetHost", "sourceId", "revision", "packId", "mode", "enabled", "state", "requestHash", "approvalApprovedAt", "deploymentStatus", "deploymentId", "createdAt", "updatedAt"] if k in item} | {
        "validationOk": bool(item.get("validationOk", False)),
        "approvalApproved": bool(item.get("approvalApproved", False)),
        "approvalFresh": bool(item.get("approvalFresh", False)),
    }


def normalize_detail(payload):
    request = payload.get("request") if isinstance(payload.get("request"), dict) else {}
    validation = payload.get("validation") if isinstance(payload.get("validation"), dict) else {}
    approval = payload.get("approval") if isinstance(payload.get("approval"), dict) else {}
    deployment = payload.get("deployment") if isinstance(payload.get("deployment"), dict) else {}
    return {
        "ok": bool(payload.get("ok", True)),
        "request": {k: request.get(k) for k in ["apiVersion", "kind", "requestId", "mode", "enabled", "targetHost", "sourceId", "revision", "packId", "instanceId", "settings", "logicalSecrets", "publish", "operatorPolicy"] if k in request},
        "state": payload.get("state"),
        "validation": {k: validation.get(k) for k in ["ok", "targetHostAllowed", "sourceApproved", "revisionApproved", "packApproved", "sourcePackLinked", "requiredLogicalSecrets", "missingLogicalSecrets", "publicAccessAllowed"] if k in validation},
        "requestHash": payload.get("requestHash"),
        "approval": {k: approval.get(k) for k in ["approved", "approvedAt", "requestHash"] if k in approval},
        "approvalFresh": bool(payload.get("approvalFresh", False)),
        "deployment": {k: deployment.get(k) for k in ["status", "deploymentId", "requestedAt", "confirmedAt", "rolledBackAt"] if k in deployment},
        "createdAt": payload.get("createdAt"),
        "updatedAt": payload.get("updatedAt"),
    }


def require_request_id(args):
    request_id = (args or {}).get("requestId")
    if not isinstance(request_id, str) or not IDENTIFIER_RE.fullmatch(request_id):
        return None, mcp_tool_result({"ok": False, "error": "invalid requestId"}, True)
    return request_id, None


def require_only_request_id(args):
    unknown = sorted(set((args or {}).keys()) - {"requestId"})
    if unknown:
        return None, mcp_tool_result({"ok": False, "error": f"unsupported argument: {unknown[0]}"}, True)
    return require_request_id(args)


def list_sources(cfg, args):
    payload, error = control_plane_json(cfg, "GET", "/api/extensions/catalog/sources")
    if error:
        return mcp_tool_result(error, True)
    sources = normalize_sources(payload)
    return mcp_tool_result({"ok": bool(payload.get("ok", True)), "summary": {"total": len(sources)}, "sources": sources})


def list_packs(cfg, args):
    payload, error = control_plane_json(cfg, "GET", "/api/extensions/catalog/packs")
    if error:
        return mcp_tool_result(error, True)
    packs = normalize_packs(payload)
    return mcp_tool_result({"ok": bool(payload.get("ok", True)), "summary": {"total": len(packs)}, "packs": packs})


def list_requests(cfg, args):
    payload, error = control_plane_json(cfg, "GET", "/api/extensions/requests")
    if error:
        return mcp_tool_result(error, True)
    items = [normalize_summary(item) for item in payload.get("items", []) if isinstance(item, dict)]
    return mcp_tool_result({"ok": bool(payload.get("ok", True)), "summary": payload.get("summary") or {"total": len(items)}, "items": items})


def get_request(cfg, args):
    request_id, error = require_only_request_id(args)
    if error:
        return error
    payload, cp_error = control_plane_json(cfg, "GET", "/api/extensions/requests/" + urllib.parse.quote(request_id, safe=""))
    if cp_error:
        return mcp_tool_result(cp_error, True)
    result = normalize_detail(payload)
    return mcp_tool_result(result, not result["ok"])


def propose(cfg, args):
    payload, error = control_plane_json(cfg, "POST", "/api/extensions/requests", args or {})
    if error:
        return mcp_tool_result(error, True)
    result = normalize_detail(payload)
    return mcp_tool_result(result, not result["ok"])


def validate(cfg, args):
    request_id, error = require_only_request_id(args)
    if error:
        return error
    payload, cp_error = control_plane_json(cfg, "POST", f"/api/extensions/requests/{urllib.parse.quote(request_id, safe='')}/validate", {})
    if cp_error:
        return mcp_tool_result(cp_error, True)
    result = normalize_detail(payload)
    return mcp_tool_result(result, not result["ok"])


def normalize_lifecycle_result(payload):
    result = {
        "ok": bool(payload.get("ok", True)),
        "requestId": payload.get("requestId"),
        "state": payload.get("state"),
        "validationOk": bool(payload.get("validationOk", False)),
        "approvalFresh": bool(payload.get("approvalFresh", False)),
        "requestHash": payload.get("requestHash"),
        "deployment": payload.get("deployment") if isinstance(payload.get("deployment"), dict) else {},
    }
    if payload.get("approval") and isinstance(payload.get("approval"), dict):
        approval = payload.get("approval")
        result["approval"] = {key: approval.get(key) for key in ["approved", "approvedAt", "requestHash"] if key in approval}
    if payload.get("message"):
        result["message"] = payload.get("message")
    return result


def request_deploy(cfg, args):
    request_id, error = require_only_request_id(args)
    if error:
        return error
    payload, cp_error = control_plane_json(cfg, "POST", f"/api/extensions/requests/{urllib.parse.quote(request_id, safe='')}/deploy", {})
    if cp_error:
        return mcp_tool_result(cp_error, True)
    result = normalize_lifecycle_result(payload)
    return mcp_tool_result(result, not result["ok"])


def approve_request(cfg, args):
    request_id, error = require_only_request_id(args)
    if error:
        return error
    payload, cp_error = control_plane_json(cfg, "POST", f"/api/extensions/requests/{urllib.parse.quote(request_id, safe='')}/approve", {})
    if cp_error:
        return mcp_tool_result(cp_error, True)
    result = normalize_lifecycle_result(payload)
    return mcp_tool_result(result, not result["ok"])


def confirm_deploy(cfg, args):
    request_id, error = require_only_request_id(args)
    if error:
        return error
    payload, cp_error = control_plane_json(cfg, "POST", f"/api/extensions/requests/{urllib.parse.quote(request_id, safe='')}/confirm", {})
    if cp_error:
        return mcp_tool_result(cp_error, True)
    result = normalize_lifecycle_result(payload)
    return mcp_tool_result(result, not result["ok"])


def rollback_deploy(cfg, args):
    request_id, error = require_only_request_id(args)
    if error:
        return error
    payload, cp_error = control_plane_json(cfg, "POST", f"/api/extensions/requests/{urllib.parse.quote(request_id, safe='')}/rollback", {"reason": "mcp-extension-rollback"})
    if cp_error:
        return mcp_tool_result(cp_error, True)
    result = normalize_lifecycle_result(payload)
    return mcp_tool_result(result, not result["ok"])


HANDLERS = {
    "list_extension_sources": list_sources,
    "list_extension_packs": list_packs,
    "list_extension_requests": list_requests,
    "get_extension_request": get_request,
    "propose_extension_instance": propose,
    "validate_extension_instance": validate,
    "request_extension_deploy": request_deploy,
    "approve_extension_request": approve_request,
    "confirm_extension_deploy": confirm_deploy,
    "rollback_extension_deploy": rollback_deploy,
}


class Server(ThreadingHTTPServer):
    allow_reuse_address = True


class Handler(BaseHTTPRequestHandler):
    server_version = "homelab-mcp-extensions/0.1"

    def log_message(self, format, *args):
        return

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
        try:
            return json.loads(self.rfile.read(length).decode("utf-8")), None
        except json.JSONDecodeError:
            return None, "invalid json"

    def do_GET(self):
        if self.path == "/health":
            return self._send(200, {"ok": True, "service": "homelab-mcp-extensions"})
        return self._send(404, {"ok": False, "error": "not found"})

    def do_POST(self):
        if self.path != "/mcp":
            return self._send(404, {"ok": False, "error": "not found"})
        body, read_error = self._read_json()
        if read_error or not isinstance(body, dict):
            return self._send(400, {"ok": False, "error": read_error or "invalid json"})
        req_id = body.get("id")
        if body.get("jsonrpc") != "2.0":
            return self._jsonrpc_error(req_id, -32600, "invalid request")
        method = body.get("method")
        params = body.get("params") or {}
        if method == "initialize":
            return self._jsonrpc_ok(req_id, {"protocolVersion": PROTOCOL_VERSION, "serverInfo": {"name": "homelab-mcp-extensions", "version": "0.1"}, "capabilities": {"tools": {}}})
        if method == "tools/list":
            cfg = self.server.runtime_config
            return self._jsonrpc_ok(req_id, {"tools": [TOOL_DEFS[name] for name in cfg.get("allowedTools", []) if name in TOOL_DEFS]})
        if method == "tools/call":
            if not isinstance(params, dict):
                return self._jsonrpc_error(req_id, -32602, "invalid params")
            name = params.get("name")
            arguments = params.get("arguments")
            if arguments is None:
                arguments = {}
            elif not isinstance(arguments, dict):
                return self._jsonrpc_error(req_id, -32602, "invalid params")
            if name not in self.server.runtime_config.get("allowedTools", []) or name not in HANDLERS:
                return self._jsonrpc_ok(req_id, mcp_tool_result({"ok": False, "error": "unsupported tool"}, True))
            return self._jsonrpc_ok(req_id, HANDLERS[name](self.server.runtime_config, arguments))
        return self._jsonrpc_error(req_id, -32601, "method not found")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", required=True)
    args = parser.parse_args()
    cfg = load_json(args.config)
    cfg.setdefault("allowedTools", SUPPORTED_TOOLS)
    cfg["allowedTools"] = [name for name in cfg["allowedTools"] if name in SUPPORTED_TOOLS]
    server = Server((cfg["bindAddress"], int(cfg["port"])), Handler)
    server.runtime_config = cfg
    server.serve_forever()


if __name__ == "__main__":
    main()
