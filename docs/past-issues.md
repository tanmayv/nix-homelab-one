# Past issues

Operational notes for previously-debugged homelab issues. Keep entries concise, with symptoms, diagnosis steps, root cause, and fix.

## 2026-05-23 — Music Assistant UI asks for server URL / `music.mundus.in` returns 502

### Symptoms

- Opening `https://music.mundus.in` showed the Music Assistant frontend, but it asked for the server URL instead of connecting automatically.
- Direct HTTP check returned a reverse-proxy failure:

  ```text
  HTTP/2 502
  ```

- `music-assistant.service` was not running:

  ```text
  Active: inactive (dead) (Result: exec-condition)
  Condition check resulted in Music Assistant being skipped.
  ```

### Debugging steps

1. Checked service status:

   ```bash
   sudo systemctl status music-assistant.service --no-pager -l
   ```

2. Checked Music Assistant from inside the `homelab` network namespace:

   ```bash
   sudo ip netns exec homelab curl -fsS http://127.0.0.1:8095/info
   ```

   This failed because the service was down.

3. Checked the public reverse proxy:

   ```bash
   curl -kIsS https://music.mundus.in
   ```

   This returned `502` while Music Assistant was inactive.

4. Inspected the unit and saw the NAS media guard:

   ```text
   ExecCondition=... grep -q " /mnt/nas/media nfs" /proc/mounts
   ```

5. The failing status showed:

   ```text
   grep: /proc/mounts: No such file or directory
   ```

6. Compared desired/evaluated config and active systemd properties. Desired config had:

   ```nix
   ProcSubset = lib.mkForce "all";
   ProtectProc = lib.mkForce "default";
   ```

   but the active service still had:

   ```text
   ProcSubset=pid
   ProtectProc=invisible
   ```

### Root cause

The current running system generation did not have the Music Assistant `/proc/mounts` visibility fix active yet. With `ProcSubset=pid` and `ProtectProc=invisible`, the service `ExecCondition` could not read `/proc/mounts`, so Music Assistant was skipped even though the NAS media mount was present.

### Solution

Deploy the current committed config through `homelab-deployd`, then start Music Assistant.

```bash
sudo homelab-deployd request --action deploy --params '{"flake":"/home/tanmay/nix-homelab-one","host":"dawnstar"}'
sudo homelab-deployd request --action confirm --params '{"deploymentId":"<id>"}'
sudo systemctl start music-assistant.service
```

Validation after the fix:

```bash
sudo systemctl is-active music-assistant.service
sudo ip netns exec homelab curl -fsS http://127.0.0.1:8095/info
curl -kIsS https://music.mundus.in
curl -kfsS https://music.mundus.in/info
```

Expected results:

- `music-assistant.service` is `active`.
- `https://music.mundus.in` returns `HTTP 200`.
- `/info` reports:

  ```json
  "status": "running"
  ```

### Notes

If the browser still asks for the server URL after the service is fixed, clear site data/localStorage for `music.mundus.in` and reload.

## 2026-05-23 — Music Assistant provider warning: HEOS needs attention

### Symptoms

- Music Assistant showed a provider warning / provider needing attention.
- Music Assistant itself was running and reachable.

### Debugging steps

1. Checked recent Music Assistant logs:

   ```bash
   sudo journalctl -u music-assistant.service -n 220 --no-pager -o short-iso \
     | rg -i "error|warning|failed|provider|heos"
   ```

2. Found repeated HEOS errors:

   ```text
   Failed to connect to HEOS controller at 192.168.0.53 after 3 attempts:
   ConnectionRefusedError: [Errno 111] Connect call failed ('192.168.0.53', 1255)
   Error loading provider(instance) heos: Failed to connect to HEOS controller
   ```

3. Inspected Music Assistant provider state without printing secrets:

   ```bash
   sudo python3 - <<'PY'
   import json
   s=json.load(open('/var/lib/music-assistant/settings.json'))
   heos=s['providers']['heos']
   print({
       'enabled': heos.get('enabled'),
       'domain': heos.get('domain'),
       'ip_address': heos.get('values',{}).get('ip_address'),
       'last_error': heos.get('last_error'),
   })
   PY
   ```

4. Tested network reachability from the Music Assistant namespace:

   ```bash
   sudo ip netns exec homelab ping -c 2 -W 2 192.168.0.53
   sudo ip netns exec homelab nc -vz -w 3 192.168.0.53 1255
   ```

   Result: ping worked, but TCP port `1255` was refused.

5. Scanned nearby LAN addresses for likely HEOS/Denon endpoints:

   ```bash
   sudo bash -c '
   for ip in 192.168.0.{50..65}; do
     ping -c1 -W1 "$ip" >/dev/null 2>&1 || continue
     printf "%s" "$ip"
     for p in 80 443 23 554 8080 8081 10443 1255 1400 5000 60006; do
       timeout 0.5 bash -c "</dev/tcp/$ip/$p" >/dev/null 2>&1 && printf " %s" "$p"
     done
     printf "\n"
   done
   '
   ```

   `192.168.0.55` had HEOS-related ports open, including `1255`.

### Root cause

The HEOS provider was configured with a stale controller IP:

```text
old: 192.168.0.53
```

The correct/current Denon HEOS controller was:

```text
new: 192.168.0.55
```

### Solution

Update the live Music Assistant state file while the service is stopped.

```bash
sudo systemctl stop music-assistant.service
sudo cp -a /var/lib/music-assistant/settings.json \
  /var/lib/music-assistant/settings.json.bak-heos-ip-$(date -u +%Y%m%dT%H%M%SZ)

sudo python3 - <<'PY'
import json
from pathlib import Path
p=Path('/var/lib/music-assistant/settings.json')
s=json.loads(p.read_text())
heos=s['providers']['heos']
heos.setdefault('values',{})['ip_address']='192.168.0.55'
heos['last_error']=None
p.write_text(json.dumps(s, indent=2) + '\n')
PY

sudo systemctl start music-assistant.service
```

Validation:

```bash
sudo systemctl is-active music-assistant.service
sudo journalctl -u music-assistant.service --since '5 minutes ago' --no-pager -o short-iso \
  | rg -i 'heos|error|warning|failed|provider'
```

Expected log lines:

```text
Discovered new HEOS player: Denon DNP-800NE
Loaded player provider HEOS
```

Expected provider state:

```json
{
  "enabled": true,
  "domain": "heos",
  "ip_address": "192.168.0.55",
  "last_error": null
}
```

### Notes

This was a live Music Assistant state/config fix, not a Nix repo change. The relevant runtime state is backed up as part of the Music Assistant state directory, but if the Denon IP changes again, update the HEOS provider IP in Music Assistant or reserve the Denon IP in DHCP.
