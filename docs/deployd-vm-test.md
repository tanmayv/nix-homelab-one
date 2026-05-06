# deployd VM Test Flow

## Goal

Provide a safe disposable environment for validating `homelab-deployd` before using it on `dawnstar`.

Current caveat:
- the VM is good for validating boot, socket API, reconcile, and health-check behavior
- full candidate `deploy -> confirm -> rollback` semantics are not yet fully reliable in the VM because NixOS self-activation inside the ephemeral VM can fail or leave rollback state incomplete
- use VM results to harden deployd, but do not treat VM self-switch behavior as production-equivalent router validation yet

The VM is intentionally minimal:
- `homelab.deployd` enabled
- `nginx` enabled on port 80
- Unix socket API enabled
- local health profiles: `base`, `ingress`
- ingress health expects only the configured VM port (`80`), not `443`
- deployd uses `switchMode = "test"` for faster, lower-risk iteration in the VM

---

## Build and run

From the repo root:

```bash
./scripts/run-deployd-vm.sh
```

This will:
- build `.#nixosConfigurations.deployd-vm.config.system.build.vm`
- start the VM

Host forwards:
- SSH: `localhost:2222`
- HTTP: `localhost:8080`

Default VM root password:

```text
root
```

---

## Basic validation

Check the demo HTTP endpoint from the host:

```bash
curl http://127.0.0.1:8080/
```

Expected response:

```text
deployd vm ok
```

SSH into the VM:

```bash
ssh -p 2222 root@127.0.0.1
```

---

## Test deployd locally in the VM

### Check status

```bash
homelab-deployd request --action status
```

### Check health

```bash
homelab-deployd request --action healthcheck --params '{"healthProfiles":["base","ingress"]}'
```

### List generations

```bash
homelab-deployd request --action list-generations
```

---

## Test a candidate deployment

Inside the VM, first clone or copy the repo to an allowed path:

```bash
git clone /host/home/tanmay/nix-homelab-config /tmp/nix-homelab-config
cd /tmp/nix-homelab-config
```

Then deploy the VM config through deployd:

Note:
- the rollback behavior described below applies only to deployments started through `homelab-deployd`
- a plain `nixos-rebuild switch` in the VM does not create a candidate deployment and will not get deployd-managed auto-rollback

```bash
homelab-deployd request \
  --action deploy \
  --params '{"flake":"/tmp/nix-homelab-config","host":"deployd-vm","timeout":"2m","healthProfiles":["base","ingress"]}'
```

If successful, the response should include:
- `deploymentId`
- `status: awaiting_confirmation`
- `rollbackDeadline`

For the VM, prefer short timeouts like `10s` or `20s` for faster iteration.

Confirm it:

```bash
homelab-deployd request \
  --action confirm \
  --params '{"deploymentId":"<deployment-id>"}'
```

---

## Test auto-rollback

Run a deployment but do **not** confirm it:

```bash
homelab-deployd request \
  --action deploy \
  --params '{"flake":"/tmp/nix-homelab-config","host":"deployd-vm","timeout":"1m","healthProfiles":["base","ingress"]}'
```

Wait for the timeout, then inspect status:

```bash
homelab-deployd request --action status
```

Expected result:
- deployment eventually becomes `rolled_back`
- `rollbackReason` should indicate confirmation timeout

---

## Test reconcile after restart

Inside the VM:

```bash
homelab-deployd request --action reconcile
```

Or directly:

```bash
homelab-deployd reconcile
```

Use this to validate state recovery after:
- daemon restart
- VM reboot
- interrupted candidate deployment

---

## Notes

- This VM is for deployd validation, not full router topology testing.
- It avoids secrets, WireGuard, dnsmasq, and the real `dawnstar` service set.
- Once the local deploy/confirm/rollback flow is trusted here, move on to `dawnstar` with stricter health profiles.
