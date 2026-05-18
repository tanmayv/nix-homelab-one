#!/usr/bin/env python3
import argparse
import json
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

from jsonschema import Draft202012Validator


SAFE_PATH_PARAM_RE = re.compile(r"^[A-Za-z0-9._:-]+$")


def load_json(path):
    with Path(path).open("r", encoding="utf-8") as f:
        return json.load(f)


def fail(message, code=1):
    print(json.dumps({"ok": False, "error": message}), file=sys.stderr)
    raise SystemExit(code)


def validate_payload(schema, payload, label):
    validator = Draft202012Validator(schema)
    errors = sorted(validator.iter_errors(payload), key=lambda e: list(e.path))
    if errors:
        problem = errors[0]
        path = ".".join(str(part) for part in problem.path) or "<root>"
        fail(f"{label} validation failed at {path}: {problem.message}")


def find_action(registry, action_id):
    matches = [item for item in registry.get("actions", []) if item.get("id") == action_id]
    if not matches:
        fail(f"unknown action id: {action_id}")
    if len(matches) != 1:
        fail(f"duplicate action id: {action_id}")
    return matches[0]


def ensure_action_identity(action, instance, ir):
    action_instance_id = action.get("instanceId")
    instance_id = instance.get("instanceId")
    ir_instance_id = ir.get("instanceId")
    if instance_id != ir_instance_id:
        fail(f"instance/IR identity mismatch: {instance_id} vs {ir_instance_id}")
    if action_instance_id is not None and action_instance_id != instance_id:
        fail(f"action instanceId does not match instance/IR identity: {action_instance_id} vs {instance_id}")



def resolve_secret(instance, logical_name):
    secret_id = (instance.get("logicalSecrets") or {}).get(logical_name)
    if not secret_id:
        fail(f"instance does not bind required logical secret: {logical_name}")
    path = Path("/run/secrets") / secret_id
    try:
        return path.read_text(encoding="utf-8").strip()
    except FileNotFoundError:
        fail(f"required secret runtime path not found: {path}")


def resolve_port(ir, service_name, port_name):
    for service in ir.get("services", []):
        if service.get("name") != service_name:
            continue
        for port in service.get("ports", []):
            if port.get("name") == port_name:
                return int(port["containerPort"])
    fail(f"unknown service/port reference: {service_name}/{port_name}")


def render_path(template, params):
    def replace(match):
        key = match.group(1)
        if key not in params:
            fail(f"missing path parameter: {key}")
        value = str(params[key])
        if not SAFE_PATH_PARAM_RE.fullmatch(value):
            fail(f"unsafe path parameter value for {key}")
        return value

    return re.sub(r"\{([A-Za-z0-9_]+)\}", replace, template)


def allowed_request(action, method, path):
    for item in action.get("allowedUpstreamRequests", []):
        template = item["path"]
        if item["method"] != method:
            continue
        template_parts = template.strip("/").split("/") if template != "/" else [""]
        path_parts = path.strip("/").split("/") if path != "/" else [""]
        if len(template_parts) != len(path_parts):
            continue
        matches = True
        for template_part, path_part in zip(template_parts, path_parts):
            if re.fullmatch(r"\{[A-Za-z0-9_]+\}", template_part):
                if not SAFE_PATH_PARAM_RE.fullmatch(path_part):
                    matches = False
                    break
                continue
            if template_part != path_part:
                matches = False
                break
        if matches:
            return True
    return False


def http_json(method, url, headers=None, body=None):
    request = urllib.request.Request(url, method=method)
    for key, value in (headers or {}).items():
        request.add_header(key, value)
    data = None
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        request.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(request, data=data, timeout=10) as response:
            raw = response.read().decode("utf-8")
            payload = json.loads(raw) if raw else None
            return response.status, payload
    except urllib.error.HTTPError as exc:
        payload = None
        try:
            payload = json.loads(exc.read().decode("utf-8"))
        except Exception:
            payload = None
        fail(f"upstream request failed with status {exc.code}: {payload}")


def invoke_radarr_search(action, instance, ir, action_input):
    runner = action["runner"]
    if action.get("service") != "radarr":
        fail(f"radarr search handler requires service=radarr, got: {action.get('service')}")
    if action.get("requiredSecrets") != ["radarr-api-key"]:
        fail("radarr search actions must require exactly the logical secret radarr-api-key")
    if runner.get("serviceName") != "app" or runner.get("portName") != "http":
        fail("radarr search handler requires runner.serviceName=app and runner.portName=http")
    port = resolve_port(ir, runner["serviceName"], runner["portName"])
    api_key = resolve_secret(instance, "radarr-api-key")
    path = "/api/v3/movie/lookup"
    if not allowed_request(action, "GET", path):
        fail("requested upstream path is not allowlisted")
    query = urllib.parse.urlencode({"term": action_input["query"]})
    _, payload = http_json("GET", f"http://127.0.0.1:{port}{path}?{query}", headers={"X-Api-Key": api_key})
    results = []
    for item in payload or []:
        results.append(
            {
                "title": item.get("title"),
                "year": item.get("year"),
                "tmdbId": item.get("tmdbId"),
            }
        )
    return {
        "ok": True,
        "actionId": action["id"],
        "resultCount": len(results),
        "results": results,
    }



def invoke_nfc_music_proxy(action, instance, ir, action_input):
    runner = action["runner"]
    if action.get("service") != "nfc-music-proxy":
        fail(f"nfc-music-proxy handler requires service=nfc-music-proxy, got: {action.get('service')}")
    if action.get("requiredSecrets") != ["proxy-token"]:
        fail("nfc-music-proxy actions must require exactly the logical secret proxy-token")
    if runner.get("serviceName") != "app" or runner.get("portName") != "http":
        fail("nfc-music-proxy handler requires runner.serviceName=app and runner.portName=http")
    port = resolve_port(ir, runner["serviceName"], runner["portName"])
    token = resolve_secret(instance, "proxy-token")
    base_url = f"http://127.0.0.1:{port}"
    headers = {"X-Proxy-Token": token}

    if action["id"].endswith(".list_tags"):
        path = "/tags"
        if not allowed_request(action, "GET", path):
            fail("requested upstream path is not allowlisted")
        _, payload = http_json("GET", base_url + path, headers=headers)
        return {
            "ok": True,
            "actionId": action["id"],
            "resultCount": len(payload or {}),
            "tags": payload or {},
        }

    if action["id"].endswith(".bind_tag"):
        tag_id = action_input["tagId"]
        path = render_path("/tag/{tag_id}", {"tag_id": tag_id})
        if not allowed_request(action, "POST", path):
            fail("requested upstream path is not allowlisted")
        body = {
            "type": action_input["type"],
        }
        if "uri" in action_input:
            body["uri"] = action_input["uri"]
        if "name" in action_input:
            body["name"] = action_input["name"]
        if "playerId" in action_input:
            body["player_id"] = action_input["playerId"]
        _, payload = http_json("POST", base_url + path, headers=headers, body=body)
        return {
            "ok": True,
            "actionId": action["id"],
            "tagId": payload["tag_id"],
            "status": "bound",
        }

    fail(f"unsupported nfc-music-proxy action: {action['id']}")


def invoke_action(action, instance, ir, action_input):
    runner = action.get("runner", {})
    if runner.get("type") == "control-plane-handler":
        if runner.get("handler") == "nfc-music-proxy":
            return invoke_nfc_music_proxy(action, instance, ir, action_input)
        fail(f"unsupported control-plane handler in prototype: {runner.get('handler')}")
    if runner.get("type") == "service-http":
        if runner.get("handler") == "radarr-search":
            return invoke_radarr_search(action, instance, ir, action_input)
        fail(f"unsupported service-http handler in prototype: {runner.get('handler')}")
    fail(f"unsupported runner type in prototype: {runner.get('type')}")


def main(argv):
    parser = argparse.ArgumentParser()
    parser.add_argument("--registry", required=True)
    parser.add_argument("--instance", required=True)
    parser.add_argument("--ir", required=True)
    parser.add_argument("--action-id", required=True)
    parser.add_argument("--input-json", default="{}")
    args = parser.parse_args(argv[1:])

    registry = load_json(args.registry)
    instance = load_json(args.instance)
    ir = load_json(args.ir)
    action = find_action(registry, args.action_id)
    action_input = json.loads(args.input_json)

    ensure_action_identity(action, instance, ir)
    validate_payload(action["inputSchema"], action_input, "input")
    result = invoke_action(action, instance, ir, action_input)
    validate_payload(action["outputSchema"], result, "output")
    print(json.dumps(result))


if __name__ == "__main__":
    main(sys.argv)
