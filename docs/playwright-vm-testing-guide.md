# Playwright VM testing guide

This guide captures the local workflow for testing the homelab control-plane UI against a disposable NixOS VM using Playwright from the current workstation.

## Goals

Use this workflow to reproduce UI/API issues safely before touching Dawnstar:

- exercise the real `core/control-plane.py` UI in a NixOS VM
- test deployd request/confirm/rollback flows without real machine deploys
- capture screenshots and JSON artifacts for review
- keep all real deployments going through `homelab-deployd` only

Do **not** use this workflow to deploy or restart Dawnstar.

## Prerequisites

From the homelab repo:

```bash
cd /home/tanmay/projects/nix/nix-homelab-config/nix-homelab-config
```

Useful host tools can be pulled temporarily with `nix shell`:

```bash
nix shell nixpkgs#sshpass nixpkgs#playwright nixpkgs#chromium
```

The Nixpkgs `playwright` package may expose Playwright as a store package rather than as a normal Node module. A reliable pattern is to require the store path directly after evaluating/building it:

```bash
PLAYWRIGHT_CORE=/nix/store/...-playwright-core-*/
CHROMIUM=/nix/store/...-chromium-*/bin/chromium
```

You can discover those paths with:

```bash
nix build --no-link --print-out-paths nixpkgs#playwright nixpkgs#chromium
```

## Build and start the deployd VM

Build the VM runner:

```bash
nix build .#nixosConfigurations.deployd-vm.config.system.build.vm --no-link --print-out-paths
```

Start it in a separate tmux window so it is easy to clean up:

```bash
tmux new-window -n deployd-vm-playwright \
  'cd /tmp && /nix/store/<vm-out>/bin/run-deployd-vm-vm; read'
```

The VM forwards:

- SSH: `127.0.0.1:2222`
- nginx port 80: `127.0.0.1:8080`

The control-plane binds to `127.0.0.1:9080` inside the VM, so expose it with an SSH tunnel:

```bash
nix shell nixpkgs#sshpass -c \
  sshpass -p root ssh -f -N \
    -L 127.0.0.1:9080:127.0.0.1:9080 \
    -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null \
    -p 2222 root@127.0.0.1
```

Smoke test:

```bash
curl -fsS http://127.0.0.1:9080/api/status | python3 -m json.tool
```

## Optional deploy fixture

For fast deploy UI tests, replace `nixos-rebuild` inside the VM with a harmless logger and create the allowed fake flake path:

```bash
nix shell nixpkgs#sshpass -c sshpass -p root ssh \
  -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null \
  -p 2222 root@127.0.0.1 'set -euo pipefail
mkdir -p /tmp/nix-homelab-config
cat > /tmp/nix-homelab-config/flake.nix <<EOF
{ description = "control-plane deploy playwright fixture"; }
EOF
cat > /tmp/fake-nixos-rebuild <<EOF
#!/bin/sh
printf "%s\\n" "$*" >> /tmp/fake-nixos-rebuild.log
exit 0
EOF
chmod +x /tmp/fake-nixos-rebuild
jq '\'' .commands.nixosRebuild = "/tmp/fake-nixos-rebuild" '\'' \
  /etc/homelab-deployd/config.json > /tmp/deployd-config.json
mv /tmp/deployd-config.json /etc/homelab-deployd/config.json
rm -f /tmp/fake-nixos-rebuild.log
homelab-deployd request --action status
'
```

This keeps deployd logic real while avoiding expensive rebuild/switch operations.

## Minimal Playwright script

Example: request a deploy from the UI, inspect state, and confirm through the API.

```js
const { chromium } = require('/nix/store/<playwright-core>/');

const BASE = 'http://127.0.0.1:9080';
const CHROMIUM = '/nix/store/<chromium>/bin/chromium';

(async () => {
  const browser = await chromium.launch({
    executablePath: CHROMIUM,
    headless: true,
    args: ['--no-sandbox'],
  });
  const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } });
  const findings = { console: [], pageErrors: [], failedResponses: [] };

  page.on('console', msg => findings.console.push({ type: msg.type(), text: msg.text() }));
  page.on('pageerror', err => findings.pageErrors.push(String(err?.message || err)));
  page.on('response', resp => {
    if (resp.status() >= 400) findings.failedResponses.push({ status: resp.status(), url: resp.url() });
  });

  await page.goto(BASE + '/', { waitUntil: 'networkidle' });
  await page.screenshot({ path: '/tmp/control-plane-before-deploy.png', fullPage: true });

  await page.locator('.nav-item[data-sec="deployd"]').click();
  await page.getByRole('button', { name: /Request deploy/i }).click();

  const pre = page.locator('#deploy-result');
  await pre.waitFor({ state: 'visible', timeout: 30000 });
  const deployPayload = JSON.parse(await pre.innerText());

  const statusAfterDeploy = await page.evaluate(async () => {
    const r = await fetch('/api/deployd/status');
    return await r.json();
  });

  let confirmPayload = null;
  let statusAfterConfirm = null;
  if (deployPayload.deploymentId) {
    confirmPayload = await page.evaluate(async (deploymentId) => {
      const r = await fetch('/api/deployd/confirm', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ deploymentId }),
      });
      return await r.json();
    }, deployPayload.deploymentId);

    statusAfterConfirm = await page.evaluate(async () => {
      const r = await fetch('/api/deployd/status');
      return await r.json();
    });
  }

  console.log(JSON.stringify({ findings, deployPayload, statusAfterDeploy, confirmPayload, statusAfterConfirm }, null, 2));
  await browser.close();
})().catch(err => {
  console.error(err?.stack || err);
  process.exit(1);
});
```

Run it with the same Nix-provided Playwright/Chromium environment:

```bash
nix shell nixpkgs#playwright nixpkgs#chromium -c node /tmp/control-plane-deploy-playwright.js \
  | tee /tmp/control-plane-deploy-playwright-result.json
```

## Useful assertions

For deploy UI work, check at least:

- page loads with no JavaScript `pageerror`
- `/api/status`, `/api/services`, `/api/secrets/inventory`, `/api/config/network` load successfully
- Request deploy returns `ok = true`
- deployd state becomes `awaiting_confirmation`
- UI does not allow duplicate deploy requests while a candidate is active
- Confirm action moves deployd state to `stable`
- Rollback action returns parseable JSON and leaves deployd socket usable
- screenshots before/after show expected UI state

## Known findings from initial run

The first manual Playwright pass found:

- Deploy request from the UI works.
- The current UI lacks first-class status polling and Confirm/Rollback buttons.
- A second deploy click while awaiting confirmation returns:

  ```json
  {
    "ok": false,
    "error": "deployment already active in state awaiting_confirmation"
  }
  ```

- Manual `/api/deployd/confirm` succeeds and moves state to `stable`.
- Rollback in the VM can emit non-JSON-prefixed output from `switch-to-configuration`, causing the control-plane wrapper to return a `raw` payload. Treat rollback JSON/socket behavior as a separate issue to test before exposing rollback prominently in the UI.

## Cleanup

Stop the SSH tunnel:

```bash
pkill -f 'ssh .*127.0.0.1:9080:127.0.0.1:9080' || true
```

Stop the VM tmux window:

```bash
tmux kill-window -t deployd-vm-playwright 2>/dev/null || true
```

Check for leftovers:

```bash
pgrep -af 'run-deployd-vm-vm|ssh .*9080' || true
```

Keep useful artifacts under `/tmp`, for example:

```text
/tmp/control-plane-deploy-playwright-result.json
/tmp/control-plane-before-deploy.png
/tmp/control-plane-after-deploy.png
```

## Safety notes

- This workflow is local VM-only.
- Do not run `nixos-rebuild switch` on Dawnstar from tests.
- Real Dawnstar deployments must use `homelab-deployd` candidate/confirm/rollback flow.
- Avoid secrets in screenshots, logs, Playwright traces, and JSON artifacts.
