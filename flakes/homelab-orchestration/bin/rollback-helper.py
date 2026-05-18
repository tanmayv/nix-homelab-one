#!/usr/bin/env python3
import argparse
import subprocess
import sys
from common import (
    load_effective_config,
    load_state,
    merge_runtime_config,
    print_json,
    save_deployment_record,
    save_state,
    utcnow_iso,
)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config")
    parser.add_argument("--state-dir")
    parser.add_argument("--deployment-id")
    parser.add_argument("--reason", default="rollback-helper")
    args = parser.parse_args()

    config = merge_runtime_config(load_effective_config(args.config), args)
    state = load_state(config)
    deployment_id = args.deployment_id or state.get("deploymentId")

    if not deployment_id or state.get("deploymentId") != deployment_id:
        print_json({"ok": True, "message": "no active matching deployment", "deploymentId": deployment_id})
        return

    if state.get("status") in ["stable", "idle", "rolled_back", "failed"]:
        print_json({"ok": True, "message": f"nothing to rollback from state {state.get('status')}"})
        return

    stable_path = state.get("stablePath")
    if not stable_path:
        raise SystemExit("No stable generation path recorded")

    state["status"] = "rollback_pending"
    save_state(config, state)

    switch_proc = subprocess.run(
        [f"{stable_path}/bin/switch-to-configuration", "switch"],
        text=True,
        capture_output=True,
    )
    switch_stdout = (switch_proc.stdout or "").strip()
    switch_stderr = (switch_proc.stderr or "").strip()
    if switch_stdout:
        print(switch_stdout, file=sys.stderr)
    if switch_stderr:
        print(switch_stderr, file=sys.stderr)
    if switch_proc.returncode != 0:
        state["status"] = "failed"
        state["lastError"] = "rollback switch failed"
        save_state(config, state)
        print_json({
            "ok": False,
            "deploymentId": deployment_id,
            "error": "rollback switch failed",
            "returncode": switch_proc.returncode,
        })
        raise SystemExit(switch_proc.returncode)

    rolled_back_to = stable_path
    state["status"] = "rolled_back"
    state["rolledBackAt"] = utcnow_iso()
    state["rollbackReason"] = args.reason
    state["candidateGeneration"] = None
    state["candidatePath"] = None
    state["rollbackDeadline"] = None
    state["rollbackUnit"] = None
    state["deploymentId"] = None
    state["lastError"] = None
    save_state(config, state)
    save_deployment_record(config, deployment_id, {
        "deploymentId": deployment_id,
        "status": "rolled_back",
        "rolledBackAt": state["rolledBackAt"],
        "rollbackReason": args.reason,
        "stablePath": stable_path,
        "rolledBackTo": rolled_back_to,
        "lastHealthReport": state.get("lastHealthReport"),
    })
    print_json({"ok": True, "deploymentId": deployment_id, "status": "rolled_back", "rollbackReason": args.reason})


if __name__ == "__main__":
    main()
