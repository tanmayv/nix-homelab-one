---
name: agent-inbox-triage
description: Handle agent-tracker inbox notifications such as "New message in inbox from coding-agent/tester-agent/dawnstar/agent-communicator". Use to read, summarize, verify delivery, and route follow-up messages safely between local and remote agents.
allowed-tools: bash read
---

# Agent Inbox Triage

Use this skill whenever the user reports a message like:

```text
New message in inbox from <agent-name>
```

or asks to check/respond to local or remote `agent-tracker` messages.

## Core workflow

1. Read the inbox with:

   ```bash
   agent-tracker-ctl read-inbox
   ```

2. If the sender is `agent-communicator`, treat the message as a user-originated instruction and use this required reply pattern:
   - immediately acknowledge receipt with `agent-tracker-ctl send-message agent-communicator "Ack: I received this and will work on it now."`
   - do the requested safe/scoped work
   - always send a final reply to `agent-communicator` with what was done, findings, and next steps, even if work is blocked or incomplete
   - if direct delivery fails, run `agent-tracker-ctl list`, retry the exact registered/qualified target, and report any delivery failure to the user

3. Summarize the new message clearly:
   - sender
   - requested review/action
   - commits/files mentioned
   - checks already run
   - whether the sender is asking for approval, review, or follow-up work

4. If the message requests review:
   - inspect the referenced diff/files before approving
   - run targeted checks when practical
   - send a concise approval/blocking message back with `agent-tracker-ctl send-message`

5. If the message reports completion:
   - capture key IDs/commits/deployment IDs
   - note remaining risks or follow-up items
   - do not ask for deployment/restart/build unless the user explicitly requested it

6. Always include next steps in the user-facing response.

## Useful commands

List local agents and pane mapping:

```bash
agent-tracker-ctl list
```

Read inbox:

```bash
agent-tracker-ctl read-inbox
```

Send a local message:

```bash
agent-tracker-ctl send-message coding-agent "message"
agent-tracker-ctl send-message tester-agent "message"
agent-tracker-ctl send-message agent-communicator "message"
```

Send a remote Dawnstar message:

```bash
agent-tracker-ctl send-message dawnstar/nix-homelab-one-agent-1 "message"
```

Inspect a tmux pane if delivery/visibility is questionable:

```bash
tmux capture-pane -p -t %1 -S -40
```

Current common pane mapping may change; verify with `agent-tracker-ctl list` or `tmux list-panes -a` before relying on it.

## Safety rules

- Do not expose secrets, tokens, request bodies, or sensitive file contents in replies.
- Do not ask Dawnstar agents to deploy/restart/build unless the user explicitly asks.
- For managed Dawnstar deploys, use `homelab-deployd`; never instruct plain `nixos-rebuild switch`.
- Keep reviewer work scoped: inspect diffs and tests; avoid sweeping unrelated local noise into commits.
- If a remote message does not arrive, verify local inbox/daemon/pane state before retrying.
- For `agent-communicator`, do not skip the initial ack or final reply; treat both as required unless the user explicitly says not to reply.

## Review response template

When approving an agent slice, use a message like:

```text
Review approved. I inspected <files/commit>, and ran <checks>. Findings: <summary>. Please commit as <scope> / proceed to <next slice>. No Dawnstar deploy unless explicitly approved.
```

When blocking:

```text
Review blocked for now. Issue: <specific issue>. Please fix <targeted change> and resend for review. No deploy.
```

## Tester-agent reports

For `tester-agent` reliability/testing reports:

1. Read the inbox.
2. Extract:
   - pass/fail matrix
   - exact reproduction commands
   - suspected root cause
   - whether local `agent-tracker.service`, tmux pane notification, registry retry, or remote delivery is implicated
3. If a real Dawnstar restart/deploy is proposed, pause and ask the user first.
4. Convert reproducible findings into small follow-up tasks for `coding-agent` or a local fix plan.
