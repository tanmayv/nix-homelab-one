#!/usr/bin/env python3
import argparse
import json
import os
import socket
import subprocess
import sys
import time
import uuid
from common import (
    FileLock,
    allowed_flake_path,
    fail_json,
    load_effective_config,
    load_state,
    merge_runtime_config,
    active_system_path,
    deadline_from_now,
    print_json,
    profile_link_info,
    rollback_unit_name,
    run,
    save_deployment_record,
    save_state,
    utcnow_iso,
)

LOCK_PATH_SUFFIX = "/locks/active.lock"


def active_lock_path(config):
    return config["stateDir"] + LOCK_PATH_SUFFIX


def ensure_deployable_state(state):
    if state.get("status") not in ["idle", "stable", "failed", "rolled_back"]:
        fail_json(f"deployment already active in state {state.get('status')}", extra={"state": state})


def command_path(config, name, fallback):
    return config.get("commands", {}).get(name, fallback)


def healthcheck_cmd(config, profiles):
    cmd = [command_path(config, "healthcheck", "homelab-healthcheck"), "--config", "/etc/homelab-deployd/config.json", "--state-dir", config["stateDir"]]
    if profiles:
        cmd += ["--health-profiles"] + profiles
    return cmd


def run_healthcheck(config, profiles):
    proc = subprocess.run(healthcheck_cmd(config, profiles), text=True, capture_output=True)
    payload = None
    stdout = (proc.stdout or "").strip()
    if stdout:
        try:
            payload = json.loads(stdout)
        except json.JSONDecodeError:
            payload = {"ok": False, "rawStdout": stdout}
    return proc.returncode == 0, payload or {"ok": False, "rawStdout": stdout, "stderr": (proc.stderr or "").strip()}


def command_status(config, _args):
    state = load_state(config)
    print_json({"ok": True, "state": state})


def command_list_generations(_config, _args):
    proc = subprocess.run(["sh", "-c", "ls -1 /nix/var/nix/profiles/system-*-link 2>/dev/null || true"], text=True, capture_output=True)
    generations = [line.strip() for line in proc.stdout.splitlines() if line.strip()]
    print_json({"ok": True, "generations": generations})


def command_healthcheck(config, args):
    proc = subprocess.run(healthcheck_cmd(config, args.health_profiles or config.get("healthProfiles", [])), text=True)
    raise SystemExit(proc.returncode)


def command_confirm(config, args):
    state = load_state(config)
    deployment_id = args.deployment_id or state.get("deploymentId")
    if not deployment_id or state.get("deploymentId") != deployment_id:
        fail_json("no matching active deployment to confirm")
    if state.get("status") not in ["candidate", "verifying", "awaiting_confirmation"]:
        fail_json(f"cannot confirm deployment from state {state.get('status')}")

    rollback_unit = state.get("rollbackUnit")
    if rollback_unit:
        subprocess.run(["systemctl", "stop", f"{rollback_unit}.timer"], check=False)
        subprocess.run(["systemctl", "stop", f"{rollback_unit}.service"], check=False)
        subprocess.run(["systemctl", "reset-failed", f"{rollback_unit}.timer", f"{rollback_unit}.service"], check=False)

    state["status"] = "stable"
    state["stableGeneration"] = state.get("candidateGeneration")
    state["stablePath"] = state.get("candidatePath")
    state["confirmedAt"] = utcnow_iso()
    state["rollbackReason"] = None
    state["candidateGeneration"] = None
    state["candidatePath"] = None
    state["rollbackDeadline"] = None
    state["rollbackUnit"] = None
    state["deploymentId"] = None
    save_state(config, state)
    save_deployment_record(config, deployment_id, {
        "deploymentId": deployment_id,
        "status": "stable",
        "confirmedAt": state["confirmedAt"],
        "stableGeneration": state["stableGeneration"],
        "stablePath": state["stablePath"],
        "lastHealthReport": state.get("lastHealthReport"),
    })
    print_json({"ok": True, "deploymentId": deployment_id, "status": "stable"})


def command_rollback(config, args):
    cmd = [command_path(config, "rollbackHelper", "homelab-rollback-helper"), "--config", "/etc/homelab-deployd/config.json", "--state-dir", config["stateDir"], "--reason", args.reason]
    if args.deployment_id:
        cmd += ["--deployment-id", args.deployment_id]
    proc = subprocess.run(cmd, text=True)
    raise SystemExit(proc.returncode)


def command_reconcile(config, _args):
    state = load_state(config)
    current = profile_link_info()
    status = state.get("status")
    changed = False

    if status in ["candidate", "verifying", "awaiting_confirmation", "rollback_pending"]:
        candidate_path = state.get("candidatePath")
        rollback_unit = state.get("rollbackUnit")
        timer_active = False
        if rollback_unit:
            timer_proc = subprocess.run(["systemctl", "is-active", f"{rollback_unit}.timer"], text=True, capture_output=True)
            timer_active = timer_proc.returncode == 0

        if candidate_path and active_system_path(current) == candidate_path and timer_active:
            result = {
                "ok": True,
                "reconciled": True,
                "state": state,
                "message": "active candidate preserved"
            }
            print_json(result)
            return

        if candidate_path and active_system_path(current) == candidate_path and not timer_active:
            state["status"] = "failed"
            state["lastError"] = "candidate active but rollback timer missing"
            changed = True
        else:
            state["status"] = "idle"
            state["candidateGeneration"] = None
            state["candidatePath"] = None
            state["deploymentId"] = None
            state["rollbackDeadline"] = None
            state["rollbackUnit"] = None
            state["lastError"] = "stale candidate state reconciled"
            changed = True

    current_path = active_system_path(current)
    if state.get("stablePath") != current_path and status in ["idle", "stable", "failed", "rolled_back"]:
        state["stableGeneration"] = current.get("generation")
        state["stablePath"] = current_path
        if status == "idle":
            state["status"] = "stable"
        changed = True

    if changed:
        save_state(config, state)

    print_json({"ok": True, "reconciled": changed, "state": state})


def verify_candidate(config, state, profiles):
    attempts = int(config.get("verifyAttempts", 1))
    poll_interval = int(config.get("verifyPollIntervalSeconds", 5))
    last_payload = None

    for attempt in range(1, attempts + 1):
        ok, payload = run_healthcheck(config, profiles)
        payload["attempt"] = attempt
        payload["attempts"] = attempts
        last_payload = payload
        state["lastHealthReport"] = payload
        state["status"] = "awaiting_confirmation" if ok else "verifying"
        save_state(config, state)
        if ok:
            return True, payload
        if attempt < attempts:
            time.sleep(poll_interval)

    return False, last_payload


def command_deploy(config, args):
    flake = args.flake
    host = args.host or config.get("hostName")
    if not flake:
        fail_json("--flake is required")
    if not host:
        fail_json("--host is required or homelab.deployd.hostName must be set")
    if not allowed_flake_path(config, flake):
        fail_json("flake path is not allowed", extra={"flake": flake, "allowedFlakePaths": config.get("allowedFlakePaths", [])})

    with FileLock(active_lock_path(config)):
        state = load_state(config)
        ensure_deployable_state(state)

        before = profile_link_info()
        deployment_id = args.deployment_id or f"{utcnow_iso().replace(':', '-')}-{uuid.uuid4().hex[:8]}"
        rollback_unit = rollback_unit_name(deployment_id)

        started_at = utcnow_iso()
        timeout_value = args.timeout or config["confirmationTimeout"]
        rollback_deadline = deadline_from_now(timeout_value)

        state.update({
            "status": "building",
            "deploymentId": deployment_id,
            "flake": flake,
            "hostName": host,
            "startedAt": started_at,
            "confirmedAt": None,
            "rolledBackAt": None,
            "rollbackReason": None,
            "lastError": None,
            "lastHealthReport": None,
            "stableGeneration": before["generation"],
            "stablePath": active_system_path(before),
        })
        save_state(config, state)

        try:
            subprocess.run([command_path(config, "nixosRebuild", "nixos-rebuild"), "build", "--flake", f"{flake}#{host}"], check=True, stdout=sys.stderr)
        except (subprocess.CalledProcessError, OSError) as exc:
            state["status"] = "failed"
            state["lastError"] = f"build failed: {exc}"
            save_state(config, state)
            fail_json("build failed", extra={"deploymentId": deployment_id})

        state["status"] = "switching"
        save_state(config, state)

        timer_armed = False
        try:
            subprocess.run([
                "systemd-run",
                "--unit",
                rollback_unit,
                f"--on-active={timeout_value}",
                command_path(config, "rollbackHelper", "homelab-rollback-helper"),
                "--config",
                "/etc/homelab-deployd/config.json",
                "--state-dir",
                config["stateDir"],
                "--deployment-id",
                deployment_id,
                "--reason",
                "confirmation-timeout",
            ], check=True, stdout=sys.stderr)
            timer_armed = True
            subprocess.run([command_path(config, "nixosRebuild", "nixos-rebuild"), config.get("switchMode", "switch"), "--flake", f"{flake}#{host}"], check=True, stdout=sys.stderr)
        except (subprocess.CalledProcessError, OSError) as exc:
            if timer_armed:
                subprocess.run(["systemctl", "stop", f"{rollback_unit}.timer"], check=False)
                subprocess.run(["systemctl", "stop", f"{rollback_unit}.service"], check=False)
                subprocess.run(["systemctl", "reset-failed", f"{rollback_unit}.timer", f"{rollback_unit}.service"], check=False)
            state["status"] = "failed"
            state["lastError"] = f"switch failed: {exc}"
            save_state(config, state)
            fail_json("switch failed", extra={"deploymentId": deployment_id})

        after = profile_link_info()
        profiles = args.health_profiles or config.get("healthProfiles", [])
        state.update({
            "status": "verifying",
            "candidateGeneration": after["generation"],
            "candidatePath": active_system_path(after),
            "rollbackDeadline": rollback_deadline,
            "rollbackUnit": rollback_unit,
        })
        save_state(config, state)

        health_ok, health_payload = verify_candidate(config, state, profiles)
        if not health_ok:
            state["status"] = "rollback_pending"
            state["lastHealthReport"] = health_payload
            save_state(config, state)
            rollback_proc = subprocess.run([
                command_path(config, "rollbackHelper", "homelab-rollback-helper"),
                "--config",
                "/etc/homelab-deployd/config.json",
                "--state-dir",
                config["stateDir"],
                "--deployment-id",
                deployment_id,
                "--reason",
                "local-healthcheck-failed",
            ], check=False, text=True, capture_output=True)
            rollback_result = {
                "ok": rollback_proc.returncode == 0,
                "returncode": rollback_proc.returncode,
            }
            stdout = (rollback_proc.stdout or "").strip()
            stderr = (rollback_proc.stderr or "").strip()
            if stdout:
                try:
                    rollback_result["payload"] = json.loads(stdout)
                except json.JSONDecodeError:
                    rollback_result["stdout"] = stdout
            if stderr:
                rollback_result["stderr"] = stderr
            fail_json("local health checks failed; rollback triggered", extra={
                "deploymentId": deployment_id,
                "health": health_payload,
                "rollbackResult": rollback_result,
            })
        save_deployment_record(config, deployment_id, {
            "deploymentId": deployment_id,
            "status": "awaiting_confirmation",
            "flake": flake,
            "hostName": host,
            "startedAt": started_at,
            "stableGeneration": before["generation"],
            "stablePath": active_system_path(before),
            "candidateGeneration": after["generation"],
            "candidatePath": active_system_path(after),
            "rollbackDeadline": rollback_deadline,
            "rollbackUnit": rollback_unit,
            "lastHealthReport": health_payload,
        })

        if args.auto_confirm or config.get("autoConfirm"):
            command_confirm(config, argparse.Namespace(deployment_id=deployment_id))
            return

        print_json({
            "ok": True,
            "deploymentId": deployment_id,
            "status": "awaiting_confirmation",
            "candidateGeneration": after["generation"],
            "rollbackDeadline": rollback_deadline,
            "rollbackUnit": rollback_unit,
            "health": health_payload,
        })


def request_to_argv(request):
    action = request.get("action")
    params = request.get("params", {}) or {}
    if action not in {"deploy", "status", "confirm", "rollback", "healthcheck", "list-generations", "reconcile"}:
        raise ValueError(f"unsupported action: {action}")

    argv = [action]
    if action == "deploy":
        if "flake" not in params:
            raise ValueError("deploy requires params.flake")
        argv += ["--flake", params["flake"]]
        if params.get("host"):
            argv += ["--host", params["host"]]
        if params.get("timeout"):
            argv += ["--timeout", params["timeout"]]
        if params.get("deploymentId"):
            argv += ["--deployment-id", params["deploymentId"]]
        if params.get("autoConfirm"):
            argv += ["--auto-confirm"]
        if params.get("healthProfiles"):
            argv += ["--health-profiles"] + list(params["healthProfiles"])
    elif action == "confirm":
        if params.get("deploymentId"):
            argv += ["--deployment-id", params["deploymentId"]]
    elif action == "rollback":
        if params.get("deploymentId"):
            argv += ["--deployment-id", params["deploymentId"]]
        if params.get("reason"):
            argv += ["--reason", params["reason"]]
    elif action == "healthcheck":
        if params.get("healthProfiles"):
            argv += ["--health-profiles"] + list(params["healthProfiles"])
    return argv


def command_request(config, args):
    request = {"action": args.action, "params": json.loads(args.params) if args.params else {}}
    sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    sock.connect(args.socket_path or config.get("socketPath"))
    with sock:
        sock.sendall((json.dumps(request) + "\n").encode("utf-8"))
        sock.shutdown(socket.SHUT_WR)
        response = b""
        while True:
            chunk = sock.recv(65536)
            if not chunk:
                break
            response += chunk
    print(response.decode("utf-8").strip())


def command_serve(config, args):
    socket_path = args.socket_path or config.get("socketPath")
    if not socket_path:
        fail_json("socket path is required")
    os.makedirs(os.path.dirname(socket_path), exist_ok=True)

    def bind_server():
        if os.path.exists(socket_path):
            os.unlink(socket_path)
        srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        srv.bind(socket_path)
        os.chmod(socket_path, 0o660)
        socket_id = None
        try:
            st = os.stat(socket_path)
            socket_id = (st.st_dev, st.st_ino)
        except OSError:
            socket_id = None
        srv.listen(16)
        return srv, socket_id

    def cleanup_socket(socket_id):
        if not os.path.exists(socket_path):
            return
        try:
            st = os.stat(socket_path)
            current_socket_id = (st.st_dev, st.st_ino)
        except OSError:
            current_socket_id = None
        if socket_id is None or current_socket_id == socket_id:
            os.unlink(socket_path)

    server, bound_socket_id = bind_server()

    config_arg = args.config or "/etc/homelab-deployd/config.json"
    script_path = os.path.abspath(__file__)

    try:
        while True:
            conn, _ = server.accept()
            with conn:
                raw = b""
                while True:
                    chunk = conn.recv(65536)
                    if not chunk:
                        break
                    raw += chunk
                try:
                    request = json.loads(raw.decode("utf-8").strip() or "{}")
                    argv = request_to_argv(request)
                    proc = subprocess.run([
                        "python3",
                        script_path,
                        "--config",
                        config_arg,
                        "--state-dir",
                        config["stateDir"],
                        *argv,
                    ], text=True, capture_output=True)
                    body = (proc.stdout or "").strip() or json.dumps({
                        "ok": proc.returncode == 0,
                        "returncode": proc.returncode,
                        "stderr": (proc.stderr or "").strip(),
                    })
                    conn.sendall((body + "\n").encode("utf-8"))
                except Exception as exc:
                    conn.sendall((json.dumps({"ok": False, "error": str(exc)}) + "\n").encode("utf-8"))
            if not os.path.exists(socket_path):
                server.close()
                server, bound_socket_id = bind_server()
    finally:
        server.close()
        cleanup_socket(bound_socket_id)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config")
    parser.add_argument("--state-dir")
    sub = parser.add_subparsers(dest="command", required=True)

    deploy = sub.add_parser("deploy")
    deploy.add_argument("--flake", required=True)
    deploy.add_argument("--host")
    deploy.add_argument("--timeout")
    deploy.add_argument("--health-profiles", nargs="+")
    deploy.add_argument("--deployment-id")
    deploy.add_argument("--auto-confirm", action="store_true")

    confirm = sub.add_parser("confirm")
    confirm.add_argument("--deployment-id")

    rollback = sub.add_parser("rollback")
    rollback.add_argument("--deployment-id")
    rollback.add_argument("--reason", default="manual-rollback")

    health = sub.add_parser("healthcheck")
    health.add_argument("--health-profiles", nargs="+")

    request = sub.add_parser("request")
    request.add_argument("--socket-path")
    request.add_argument("--action", required=True)
    request.add_argument("--params")

    serve = sub.add_parser("serve")
    serve.add_argument("--socket-path")

    sub.add_parser("status")
    sub.add_parser("list-generations")
    sub.add_parser("reconcile")

    args = parser.parse_args()
    config = merge_runtime_config(load_effective_config(args.config), args)

    if args.command == "deploy":
        command_deploy(config, args)
    elif args.command == "status":
        command_status(config, args)
    elif args.command == "confirm":
        command_confirm(config, args)
    elif args.command == "rollback":
        command_rollback(config, args)
    elif args.command == "healthcheck":
        command_healthcheck(config, args)
    elif args.command == "list-generations":
        command_list_generations(config, args)
    elif args.command == "reconcile":
        command_reconcile(config, args)
    elif args.command == "request":
        command_request(config, args)
    elif args.command == "serve":
        command_serve(config, args)


if __name__ == "__main__":
    main()
