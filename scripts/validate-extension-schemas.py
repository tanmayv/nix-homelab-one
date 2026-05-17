#!/usr/bin/env python3
import json
import sys
from pathlib import Path

from jsonschema import FormatChecker
from jsonschema.validators import validator_for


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


def main(argv):
    if len(argv) < 3 or len(argv[1:]) % 2 != 0:
        print("usage: validate-extension-schemas.py <schema> <data> [<schema> <data> ...]", file=sys.stderr)
        return 2
    rc = 0
    for i in range(1, len(argv), 2):
        rc |= validate(argv[i], argv[i + 1])
    return rc


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
