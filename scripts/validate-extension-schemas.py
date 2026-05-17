#!/usr/bin/env python3
import argparse
import json
import re
import sys
from pathlib import Path

from jsonschema import FormatChecker
from jsonschema.validators import validator_for


SAFE_IDENTIFIER_RE = re.compile(r"^[a-z0-9]+(?:[._-][a-z0-9]+)*$")


def load_json(path):
    with Path(path).open("r", encoding="utf-8") as f:
        return json.load(f)


def validate(schema_path, data_path):
    schema = load_json(schema_path)
    data = load_json(data_path)
    validator_cls = validator_for(schema)
    validator_cls.check_schema(schema)
    validator = validator_cls(schema, format_checker=FormatChecker())
    errors = sorted(validator.iter_errors(data), key=lambda e: list(e.path))
    if errors:
        print(f"validation failed: {data_path} against {schema_path}", file=sys.stderr)
        for err in errors:
            path = ".".join(str(part) for part in err.path) or "<root>"
            print(f"  {path}: {err.message}", file=sys.stderr)
        return 1
    print(f"ok: {data_path}")
    return 0


def validate_dir(schema_path, dir_path):
    path = Path(dir_path)
    if not path.is_dir():
        print(f"validation failed: not a directory: {dir_path}", file=sys.stderr)
        return 1
    rc = 0
    files = sorted(path.glob("*.json"))
    if not files:
        print(f"ok: no json files in {dir_path}")
        return 0
    for item in files:
        rc |= validate(schema_path, str(item))
    return rc


def is_safe_identifier(value):
    return isinstance(value, str) and SAFE_IDENTIFIER_RE.fullmatch(value) is not None


def cross_validate(registry_path, instance_path, pack_path, ir_path):
    registry = load_json(registry_path)
    instance = load_json(instance_path)
    pack = load_json(pack_path)
    ir = load_json(ir_path)
    errors = []

    sources = {source["id"]: source for source in registry["sources"]}
    source = sources.get(instance["sourceId"])
    if source is None:
        errors.append(f"instance sourceId not found in registry: {instance['sourceId']}")
    elif instance["revision"] not in {item["rev"] for item in source["approvedRevisions"]}:
        errors.append(f"instance revision not approved for sourceId {instance['sourceId']}: {instance['revision']}")

    if instance["packId"] != pack["packId"]:
        errors.append(f"instance packId {instance['packId']} does not match pack metadata {pack['packId']}")
    if pack["renderApiVersion"] != ir["apiVersion"]:
        errors.append(f"pack renderApiVersion {pack['renderApiVersion']} does not match IR apiVersion {ir['apiVersion']}")
    if instance["instanceId"] != ir["instanceId"]:
        errors.append(f"instanceId mismatch between instance and IR: {instance['instanceId']} vs {ir['instanceId']}")

    services = {service["name"]: service for service in ir["services"]}
    instance_secret_names = set((instance.get("logicalSecrets") or {}).keys())
    pack_secret_names = {item["name"] for item in pack.get("logicalSecrets", [])}
    pack_capabilities = {item["capability"] for item in pack.get("capabilityRequests", [])}

    if not all(is_safe_identifier(name) for name in instance_secret_names):
        errors.append("instance.logicalSecrets keys must use safe identifiers")
    if not all(is_safe_identifier(value) for value in (instance.get("logicalSecrets") or {}).values()):
        errors.append("instance.logicalSecrets values must use safe identifiers")
    if not all(is_safe_identifier(name) for name in pack_secret_names):
        errors.append("pack.logicalSecrets names must use safe identifiers")

    for service in ir["services"]:
        runtime = service["runtime"]
        if runtime["type"] == "package-command" and not runtime.get("command"):
            errors.append(f"service {service['name']} runtime.type=package-command requires command")
        if runtime["type"] == "oci-image" and not runtime.get("image"):
            errors.append(f"service {service['name']} runtime.type=oci-image requires image")
        for ref in service.get("secretRefs", []):
            logical_name = ref["logicalName"]
            if not is_safe_identifier(logical_name):
                errors.append(f"service {service['name']} secretRef logicalName must use a safe identifier: {logical_name}")
            if not is_safe_identifier(ref["secretId"]):
                errors.append(f"service {service['name']} secretRef secretId must use a safe identifier: {ref['secretId']}")
            if logical_name not in instance_secret_names:
                errors.append(f"service {service['name']} secretRef logicalName missing from instance.logicalSecrets: {logical_name}")
            if pack_secret_names and logical_name not in pack_secret_names:
                errors.append(f"service {service['name']} secretRef logicalName missing from pack.logicalSecrets: {logical_name}")

    for grant in ir.get("capabilityGrants", []):
        capability = grant["capability"]
        if pack_capabilities and capability not in pack_capabilities:
            errors.append(f"IR capabilityGrant not declared by pack metadata: {capability}")

    def service_exists(name):
        return name in services

    def port_exists(service_name, port_name):
        return any(port["name"] == port_name for port in services.get(service_name, {}).get("ports", []))

    def state_dir_exists(service_name, logical_name):
        return any(item["logicalName"] == logical_name for item in services.get(service_name, {}).get("stateDirs", []))

    for check in ir.get("healthChecks", []):
        if not service_exists(check["service"]):
            errors.append(f"healthCheck references unknown service: {check['service']}")
        elif check.get("portName") and not port_exists(check["service"], check["portName"]):
            errors.append(f"healthCheck references unknown port {check['portName']} on service {check['service']}")

    for publish in ir.get("publishRequests", []):
        if not service_exists(publish["service"]):
            errors.append(f"publishRequest references unknown service: {publish['service']}")
        elif not port_exists(publish["service"], publish["portName"]):
            errors.append(f"publishRequest references unknown port {publish['portName']} on service {publish['service']}")
        if publish.get("access") == "public" and not (instance.get("operatorPolicy") or {}).get("allowPublicExposure", False):
            errors.append(f"public publishRequest requires operatorPolicy.allowPublicExposure for instance {instance['instanceId']}")

    for item in ir.get("backupItems", []):
        if not service_exists(item["service"]):
            errors.append(f"backupItem references unknown service: {item['service']}")
        elif not state_dir_exists(item["service"], item["stateDir"]):
            errors.append(f"backupItem references unknown stateDir {item['stateDir']} on service {item['service']}")

    if errors:
        print("cross validation failed:", file=sys.stderr)
        for error in errors:
            print(f"  {error}", file=sys.stderr)
        return 1

    print("ok: cross validation")
    return 0


def main(argv):
    parser = argparse.ArgumentParser()
    parser.add_argument("pairs", nargs="*", metavar=("SCHEMA", "DATA"))
    parser.add_argument("--dir-schema", nargs=2, action="append", default=[], metavar=("SCHEMA", "DIR"))
    parser.add_argument("--cross-check", nargs=4, metavar=("REGISTRY", "INSTANCE", "PACK", "IR"))
    args = parser.parse_args(argv[1:])

    if not args.pairs or len(args.pairs) % 2 != 0:
        print("usage: validate-extension-schemas.py <schema> <data> [<schema> <data> ...] [--cross-check <registry> <instance> <pack> <ir>]", file=sys.stderr)
        return 2

    rc = 0
    for i in range(0, len(args.pairs), 2):
        rc |= validate(args.pairs[i], args.pairs[i + 1])
    for schema_path, dir_path in args.dir_schema:
        rc |= validate_dir(schema_path, dir_path)
    if args.cross_check:
        rc |= cross_validate(*args.cross_check)
    return rc


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
