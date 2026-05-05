#!/usr/bin/env python3
import argparse
import subprocess
from common import load_effective_config, merge_runtime_config, print_json


def command_path(config, name, fallback):
    return config.get("commands", {}).get(name, fallback)


def check_command(name, cmd, ok_returncodes={0}, transform=None, predicate=None):
    proc = subprocess.run(cmd, text=True, capture_output=True)
    stdout = (proc.stdout or "").strip()
    stderr = (proc.stderr or "").strip()
    value = transform(stdout) if transform else stdout
    ok = proc.returncode in ok_returncodes
    if predicate is not None:
        ok = ok and predicate(value)
    return {
        "name": name,
        "ok": ok,
        "returncode": proc.returncode,
        "stdout": value,
        "stderr": stderr,
    }


def systemctl_active(config, unit):
    proc = subprocess.run([command_path(config, "systemctl", "systemctl"), "is-active", unit], text=True, capture_output=True)
    status = (proc.stdout or "").strip()
    if proc.returncode == 4:
        return {"name": f"service:{unit}", "ok": True, "skipped": True, "reason": "unit-not-found"}
    return {"name": f"service:{unit}", "ok": proc.returncode == 0, "status": status, "returncode": proc.returncode}


def build_checks(config, profiles):
    health_cfg = config.get("health", {})
    required = health_cfg.get("requiredServices", {})
    ingress_ports = health_cfg.get("ingressPorts", [80, 443])
    checks = []

    if "base" in profiles:
        checks.append(check_command("system-running", [command_path(config, "systemctl", "systemctl"), "is-system-running"], ok_returncodes={0, 1}))

    if "router" in profiles:
        lan = health_cfg.get("lanInterface")
        upstream = health_cfg.get("upstreamInterface")
        if lan:
            checks.append(check_command(f"interface:{lan}", [command_path(config, "ip", "ip"), "addr", "show", "dev", lan]))
        if upstream:
            checks.append(check_command(f"interface:{upstream}", [command_path(config, "ip", "ip"), "addr", "show", "dev", upstream]))
        checks.append(check_command("default-route", [command_path(config, "ip", "ip"), "route", "show", "default"]))
        for unit in required.get("router", []):
            checks.append(systemctl_active(config, unit))

    if "ingress" in profiles:
        for port in ingress_ports:
            checks.append(check_command(
                f"listen:{port}",
                [command_path(config, "sh", "sh"), "-c", f"{command_path(config, 'ss', 'ss')} -ltn '( sport = :{port} )' | {command_path(config, 'tail', 'tail')} -n +2"],
                transform=bool,
                predicate=bool,
            ))
        for unit in required.get("ingress", []):
            checks.append(systemctl_active(config, unit))

    if "vpn" in profiles:
        for unit in required.get("vpn", []):
            checks.append(systemctl_active(config, unit))

    if "services" in profiles:
        for unit in required.get("services", []):
            checks.append(systemctl_active(config, unit))

    return checks


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config")
    parser.add_argument("--state-dir")
    parser.add_argument("--health-profiles", nargs="+")
    args = parser.parse_args()

    config = merge_runtime_config(load_effective_config(args.config), args)
    profiles = args.health_profiles or config.get("healthProfiles", ["base"])
    checks = build_checks(config, profiles)
    ok = all(item.get("ok", False) for item in checks)
    payload = {"ok": ok, "profiles": profiles, "checks": checks}
    print_json(payload)
    raise SystemExit(0 if ok else 1)


if __name__ == "__main__":
    main()
