{
  config,
  lib,
  nixPiAgent,
  options,
  pkgs,
  ...
}: let
  lanIp = lib.head (lib.splitString "/" config.homelab.core.network.router.lanAddress);
  upstreamIp = lib.head (lib.splitString "/" config.homelab.core.network.router.upstreamAddress);
  configRepoPath = "/home/tanmay/nix-homelab-one";
  hueBulb1RedScript = pkgs.writeShellScript "hue-bulb-1-red" ''
    set -euo pipefail
    ${pkgs.curl}/bin/curl -fsS --get --data-urlencode 'cmnd=ZbSend {"Device":"HueBulb1","Endpoint":11,"Send":{"Power":"ON"}}' 'http://tasmota.mundus.in/cm' >/dev/null
    ${pkgs.curl}/bin/curl -fsS --get --data-urlencode 'cmnd=ZbSend {"Device":"HueBulb1","Endpoint":11,"Send":{"Dimmer":254}}' 'http://tasmota.mundus.in/cm' >/dev/null
    ${pkgs.curl}/bin/curl -fsS --get --data-urlencode 'cmnd=ZbSend {"Device":"HueBulb1","Endpoint":11,"Send":{"Color":"FF0000"}}' 'http://tasmota.mundus.in/cm' >/dev/null
  '';
  hueBulb1WarmWhiteScript = pkgs.writeShellScript "hue-bulb-1-warm-white" ''
    set -euo pipefail
    ${pkgs.curl}/bin/curl -fsS --get --data-urlencode 'cmnd=ZbSend {"Device":"HueBulb1","Endpoint":11,"Send":{"Power":"ON"}}' 'http://tasmota.mundus.in/cm' >/dev/null
    ${pkgs.curl}/bin/curl -fsS --get --data-urlencode 'cmnd=ZbSend {"Device":"HueBulb1","Endpoint":11,"Send":{"Dimmer":254}}' 'http://tasmota.mundus.in/cm' >/dev/null
    ${pkgs.curl}/bin/curl -fsS --get --data-urlencode 'cmnd=ZbSend {"Device":"HueBulb1","Endpoint":11,"Send":{"CT":366}}' 'http://tasmota.mundus.in/cm' >/dev/null
  '';
  hueBulbGardenRedScript = pkgs.writeShellScript "hue-bulb-garden-red" ''
    set -euo pipefail
    ${pkgs.curl}/bin/curl -fsS --get --data-urlencode 'cmnd=ZbSend {"Device":"HueBulbGarden","Endpoint":11,"Send":{"Power":"ON"}}' 'http://tasmota.mundus.in/cm' >/dev/null
    ${pkgs.curl}/bin/curl -fsS --get --data-urlencode 'cmnd=ZbSend {"Device":"HueBulbGarden","Endpoint":11,"Send":{"Dimmer":254}}' 'http://tasmota.mundus.in/cm' >/dev/null
    ${pkgs.curl}/bin/curl -fsS --get --data-urlencode 'cmnd=ZbSend {"Device":"HueBulbGarden","Endpoint":11,"Send":{"Color":"FF0000"}}' 'http://tasmota.mundus.in/cm' >/dev/null
  '';
  hueBulbGardenWarmWhiteScript = pkgs.writeShellScript "hue-bulb-garden-warm-white" ''
    set -euo pipefail
    ${pkgs.curl}/bin/curl -fsS --get --data-urlencode 'cmnd=ZbSend {"Device":"HueBulbGarden","Endpoint":11,"Send":{"Power":"ON"}}' 'http://tasmota.mundus.in/cm' >/dev/null
    ${pkgs.curl}/bin/curl -fsS --get --data-urlencode 'cmnd=ZbSend {"Device":"HueBulbGarden","Endpoint":11,"Send":{"Dimmer":254}}' 'http://tasmota.mundus.in/cm' >/dev/null
    ${pkgs.curl}/bin/curl -fsS --get --data-urlencode 'cmnd=ZbSend {"Device":"HueBulbGarden","Endpoint":11,"Send":{"CT":366}}' 'http://tasmota.mundus.in/cm' >/dev/null
  '';
  heosPlayMeteoraScript = pkgs.writeShellScript "heos-play-meteora" ''
    set -euo pipefail
    ${pkgs.python3}/bin/python - <<'PY'
    import socket

    player_ip = '192.168.0.53'
    player_port = 1255
    player_id = -675947955
    source_id = -1862524749
    container_id = '64$7$4'
    add_criteria = 4  # replace and play

    command = f'heos://browse/add_to_queue?pid={player_id}&sid={source_id}&cid={container_id}&aid={add_criteria}\r\n'
    with socket.create_connection((player_ip, player_port), timeout=5) as sock:
        sock.settimeout(5)
        sock.sendall(command.encode())
        response = sock.recv(65535).decode(errors='replace')
    if 'result": "success"' not in response:
        raise SystemExit(f'HEOS command failed: {response}')
    PY
  '';
  haStatusServer = pkgs.writeText "ha-status-server.py" ''
    import datetime
    import http.server
    import json
    import threading
    import time
    import urllib.error
    import urllib.request

    HASS_URL = "http://10.27.0.2:8123"
    TOKEN_FILE = "/run/secrets/home_assistant_long_lived_token"
    ENTITIES = {
        "living_room_tapo_motion": "binary_sensor.tapo_t100_2_occupancy",
        "living_room_motion_light_a": "binary_sensor.motion_light_a_motion",
        "living_room_light": "switch.livingroomzbmini",
        "kitchen_motion": "binary_sensor.tapo_t100_3_occupancy",
        "kitchen_bulb": "switch.kitchen_bulb",
        "kitchen_tubelight": "switch.kitchen_tubelight",
        "garden_motion": "binary_sensor.tapo_t100_4_occupancy",
        "garden_light": "switch.gardenzbmini",
        "office_motion": "binary_sensor.office_motion",
        "office_tubelight": "switch.office_tubelight",
        "office_bulbs": "switch.office_bulbs",
        "office_fan": "switch.office_fan",
        "door_sensor": "binary_sensor.door_sensor",
    }
    ROOMS = {
        "living_room": {
            "motions": ["living_room_tapo_motion", "living_room_motion_light_a"],
            "lights": ["living_room_light"],
            "off_delay_seconds": 1800,
        },
        "kitchen": {
            "motions": ["kitchen_motion"],
            "lights": ["kitchen_bulb", "kitchen_tubelight"],
            "off_delay_seconds": 300,
        },
        "garden": {
            "motions": ["garden_motion"],
            "lights": ["garden_light"],
            "off_delay_seconds": 60,
        },
        "office": {
            "motions": ["office_motion"],
            "lights": ["office_tubelight", "office_bulbs", "office_fan"],
            "off_delay_seconds": 1800,
        },
    }
    POLL_SECONDS = 5
    HISTORY_LIMIT = 5
    ENTITY_LABELS = {
        "living_room_tapo_motion": "Living room Tapo motion",
        "living_room_motion_light_a": "Living room Motion Light A",
        "living_room_light": "Living room light",
        "kitchen_motion": "Kitchen motion",
        "kitchen_bulb": "Kitchen bulb",
        "kitchen_tubelight": "Kitchen tubelight",
        "garden_motion": "Garden motion",
        "garden_light": "Garden switch",
        "office_motion": "Office motion",
        "office_tubelight": "Office tubelight",
        "office_bulbs": "Office bulbs",
        "office_fan": "Office fan",
        "door_sensor": "Door sensor",
    }
    STATE = {"updated_at": None, "entities": {}, "history": {}, "error": None}
    STATE_LOCK = threading.Lock()

    HTML = r"""<!doctype html>
    <html lang="en">
    <head>
      <meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <title>Home Status</title>
      <style>
        :root { color-scheme: dark; font-family: system-ui, sans-serif; }
        body { margin: 0; min-height: 100vh; display: grid; place-items: center; background: #0f172a; color: #e2e8f0; }
        main { width: min(720px, calc(100vw - 32px)); }
        h1 { font-size: clamp(2rem, 6vw, 4rem); margin: 0 0 1rem; }
        .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 1rem; }
        .card { background: #1e293b; border: 1px solid #334155; border-radius: 18px; padding: 1.25rem; box-shadow: 0 20px 60px #0006; }
        .label { color: #94a3b8; font-size: .95rem; }
        .state { font-size: 2.4rem; font-weight: 800; margin-top: .4rem; text-transform: uppercase; }
        .on { color: #86efac; }
        .off { color: #fca5a5; }
        .unknown { color: #fde68a; }
        footer { margin-top: 1rem; color: #94a3b8; }
        .history { margin-top: 1rem; }
        .history h2 { margin: 0 0 1rem; }
        .history-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(260px, 1fr)); gap: 1rem; }
        .history-list { margin: .75rem 0 0; padding-left: 1.1rem; color: #cbd5e1; }
        .history-list li { margin: .25rem 0; }
      </style>
    </head>
    <body>
      <main>
        <h1>Home Status</h1>
        <div class="grid">
          <section class="card"><div class="label">Living room Tapo motion</div><div id="living_room_tapo_motion" class="state unknown">…</div></section>
          <section class="card"><div class="label">Living room Motion Light A</div><div id="living_room_motion_light_a" class="state unknown">…</div></section>
          <section class="card"><div class="label">Living room light</div><div id="living_room_light" class="state unknown">…</div></section>
          <section class="card"><div class="label">Living room turn-off</div><div id="living_room_turn_off" class="state unknown">…</div></section>
          <section class="card"><div class="label">Kitchen motion</div><div id="kitchen_motion" class="state unknown">…</div></section>
          <section class="card"><div class="label">Kitchen bulb</div><div id="kitchen_bulb" class="state unknown">…</div></section>
          <section class="card"><div class="label">Kitchen tubelight</div><div id="kitchen_tubelight" class="state unknown">…</div></section>
          <section class="card"><div class="label">Kitchen turn-off</div><div id="kitchen_turn_off" class="state unknown">…</div></section>
          <section class="card"><div class="label">Garden motion</div><div id="garden_motion" class="state unknown">…</div></section>
          <section class="card"><div class="label">Garden switch</div><div id="garden_light" class="state unknown">…</div></section>
          <section class="card"><div class="label">Garden turn-off</div><div id="garden_turn_off" class="state unknown">…</div></section>
          <section class="card"><div class="label">Office motion</div><div id="office_motion" class="state unknown">…</div></section>
          <section class="card"><div class="label">Office tubelight</div><div id="office_tubelight" class="state unknown">…</div></section>
          <section class="card"><div class="label">Office bulbs</div><div id="office_bulbs" class="state unknown">…</div></section>
          <section class="card"><div class="label">Office fan</div><div id="office_fan" class="state unknown">…</div></section>
          <section class="card"><div class="label">Office turn-off</div><div id="office_turn_off" class="state unknown">…</div></section>
          <section class="card"><div class="label">Door sensor</div><div id="door_sensor" class="state unknown">…</div></section>
        </div>
        <section class="card history">
          <h2>Last 5 updates</h2>
          <div id="history" class="history-grid"></div>
        </section>
        <footer id="updated">Loading…</footer>
      </main>
      <script>
        const turnOffs = {
          living_room: { at: null, fallback: '…' },
          kitchen: { at: null, fallback: '…' },
          garden: { at: null, fallback: '…' },
          office: { at: null, fallback: '…' },
        };

        function cls(state) { return state === 'on' ? 'state on' : state === 'off' ? 'state off' : 'state unknown'; }

        function countdownLabel(msRemaining) {
          const seconds = Math.max(0, Math.ceil(msRemaining / 1000));
          if (seconds === 0) return 'any moment';
          return 'in ' + Math.floor(seconds / 60) + ':' + String(seconds % 60).padStart(2, '0');
        }

        function updateCountdown() {
          for (const [room, estimate] of Object.entries(turnOffs)) {
            const el = document.getElementById(room + '_turn_off');
            if (!estimate.at) {
              el.textContent = estimate.fallback;
            } else {
              el.textContent = countdownLabel(estimate.at.getTime() - Date.now());
            }
          }
        }

        function renderHistory(data) {
          const root = document.getElementById('history');
          root.innerHTML = "";
          for (const [key, entries] of Object.entries(data.history || {})) {
            const card = document.createElement('section');
            card.className = 'card';
            const label = document.createElement('div');
            label.className = 'label';
            label.textContent = data.labels[key] || key;
            const list = document.createElement('ol');
            list.className = 'history-list';
            for (const entry of entries) {
              const item = document.createElement('li');
              item.textContent = entry.state + ' @ ' + new Date(entry.timestamp).toLocaleString();
              list.appendChild(item);
            }
            card.appendChild(label);
            card.appendChild(list);
            root.appendChild(card);
          }
        }

        async function refresh() {
          try {
            const res = await fetch('/api/status', { cache: 'no-store' });
            if (!res.ok) throw new Error('HTTP ' + res.status);
            const data = await res.json();
            for (const [key, value] of Object.entries(data.entities)) {
              const el = document.getElementById(key);
              el.textContent = value.state;
              el.className = cls(value.state);
            }
            for (const [room, estimate] of Object.entries(data.turn_offs)) {
              turnOffs[room].at = estimate.turn_off_at ? new Date(estimate.turn_off_at) : null;
              turnOffs[room].fallback = estimate.label;
              const el = document.getElementById(room + '_turn_off');
              el.className = estimate.seconds_remaining === null ? 'state unknown' : 'state off';
            }
            updateCountdown();
            renderHistory(data);
            document.getElementById('updated').textContent = 'Updated ' + new Date(data.updated_at).toLocaleString();
          } catch (err) {
            document.getElementById('updated').textContent = 'Update failed: ' + err;
          }
        }
        refresh();
        setInterval(refresh, 10000);
        setInterval(updateCountdown, 1000);
      </script>
    </body>
    </html>"""

    def token():
        with open(TOKEN_FILE, "r", encoding="utf-8") as f:
            return f.read().strip()

    def parse_ha_time(value):
        if not value:
            return None
        return datetime.datetime.fromisoformat(value.replace("Z", "+00:00"))

    def hass_state(entity_id):
        req = urllib.request.Request(
            f"{HASS_URL}/api/states/{entity_id}",
            headers={"Authorization": f"Bearer {token()}", "Content-Type": "application/json"},
        )
        with urllib.request.urlopen(req, timeout=5) as resp:
            data = json.load(resp)
        return {
            "entity_id": data["entity_id"],
            "state": data["state"],
            "last_changed": data.get("last_changed"),
            "last_updated": data.get("last_updated"),
            "attributes": data.get("attributes", {}),
        }

    def estimate_turn_off(entities, room):
        spec = ROOMS[room]
        motions = [entities.get(name, {}) for name in spec["motions"]]
        lights = [entities.get(name, {}) for name in spec["lights"]]
        if not any(light.get("state") == "on" for light in lights):
            return {"label": "lights are off", "turn_off_at": None, "seconds_remaining": None}
        if any(motion.get("state") == "on" for motion in motions):
            return {"label": f"{spec['off_delay_seconds'] // 60} min after all motion stops", "turn_off_at": None, "seconds_remaining": None}
        if not motions or any(motion.get("state") != "off" for motion in motions):
            return {"label": "waiting for sensors", "turn_off_at": None, "seconds_remaining": None}
        changed_times = [parse_ha_time(motion.get("last_changed")) for motion in motions]
        changed_times = [changed for changed in changed_times if changed is not None]
        if not changed_times:
            return {"label": "unknown", "turn_off_at": None, "seconds_remaining": None}
        off_at = max(changed_times) + datetime.timedelta(seconds=spec["off_delay_seconds"])
        remaining = max(0, int((off_at - datetime.datetime.now(datetime.timezone.utc)).total_seconds()))
        if remaining == 0:
            label = "any moment"
        else:
            label = f"in {remaining // 60}:{remaining % 60:02d}"
        return {"label": label, "turn_off_at": off_at.isoformat(), "seconds_remaining": remaining}

    def turn_offs(entities):
        return {room: estimate_turn_off(entities, room) for room in ROOMS}

    def update_history(entities):
        history = {key: list(values) for key, values in STATE.get("history", {}).items()}
        now = datetime.datetime.now(datetime.timezone.utc).isoformat()
        for key, entity in entities.items():
            timestamp = entity.get("last_updated") or entity.get("last_changed") or now
            state = entity.get("state", "unknown")
            entries = history.setdefault(key, [])
            if not entries or entries[0].get("state") != state or entries[0].get("timestamp") != timestamp:
                entries.insert(0, {"timestamp": timestamp, "state": state})
                del entries[HISTORY_LIMIT:]
        return history

    def refresh_state():
        try:
            entities = {name: hass_state(entity_id) for name, entity_id in ENTITIES.items()}
            payload = {
                "updated_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
                "entities": entities,
                "turn_offs": turn_offs(entities),
                "history": update_history(entities),
                "labels": ENTITY_LABELS,
                "error": None,
            }
        except Exception as exc:
            payload = {
                "updated_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
                "entities": STATE.get("entities", {}),
                "turn_offs": turn_offs(STATE.get("entities", {})),
                "history": STATE.get("history", {}),
                "labels": ENTITY_LABELS,
                "error": str(exc),
            }
        with STATE_LOCK:
            STATE.update(payload)

    def poll_loop():
        while True:
            refresh_state()
            time.sleep(POLL_SECONDS)

    refresh_state()
    threading.Thread(target=poll_loop, daemon=True).start()

    class Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self, fmt, *args):
            return

        def send(self, status, content_type, body):
            if isinstance(body, str):
                body = body.encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", content_type)
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            if self.path in ("/", "/index.html"):
                self.send(200, "text/html; charset=utf-8", HTML)
                return
            if self.path == "/api/status":
                with STATE_LOCK:
                    payload = dict(STATE)
                self.send(200 if payload.get("error") is None else 502, "application/json", json.dumps(payload))
                return
            self.send(404, "text/plain; charset=utf-8", "not found")

    http.server.ThreadingHTTPServer(("127.0.0.1", 8091), Handler).serve_forever()
  '';
in {
  imports = [
    ./users.nix
    ./home-manager.nix
    ./agent-registry.nix
    ./migrations/extensions-canary.nix
  ];

  networking.hostName = "dawnstar";
  system.stateVersion = "25.05";

  # Ghostty (and other GPU-accelerated apps) needs an OpenGL/EGL stack.
  # nixpkgs has renamed these options over time; enable whichever exists.
  hardware = lib.mkMerge [
    (lib.mkIf (lib.hasAttrByPath ["hardware" "graphics" "enable"] options) {
      graphics = {
        enable = true;
        enable32Bit = true;
      };
    })
    (lib.mkIf (
        (lib.hasAttrByPath ["hardware" "opengl" "enable"] options)
        && !(lib.hasAttrByPath ["hardware" "graphics" "enable"] options)
      ) {
        opengl = {
          enable = true;
        };
      })
  ];

  # Be explicit about default layout: QWERTY (US) instead of Dvorak.
  console.keyMap = "us";
  services.xserver.xkb = {
    layout = "us";
    variant = "";
  };

  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 10;
  boot.loader.efi.canTouchEfiVariables = true;

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  nix.gc = {
    automatic = true;
    dates = "weekly";
    randomizedDelaySec = "1h";
    options = "--delete-older-than 30d";
  };
  nix.optimise.automatic = true;

  programs.zsh.enable = true;
  users.defaultUserShell = pkgs.zsh;

  services.openssh = {
    enable = true;
    # Keep port 22 for LAN/upstream access, and expose a non-default SSH port
    # to WireGuard/VPN clients via homelab.firewall.extraVpnTcpPorts below.
    ports = [22 2222];
    settings = {
      PasswordAuthentication = true;
      KbdInteractiveAuthentication = true;
      PermitRootLogin = "no";
    };
  };

  programs.firefox.enable = true;

  environment.systemPackages = with pkgs; [
    tmux
    codex
    dnsutils
    git
    ghostty
    foot
    fuzzel
    localsend
    nixPiAgent.packages.${pkgs.system}.pi-agent
    (writeShellScriptBin "switch-dawnstar" ''
      #!${bash}/bin/bash
      set -euo pipefail
      cd ${lib.escapeShellArg configRepoPath}
      sudo -v
      exec sudo ${pkgs.nixos-rebuild}/bin/nixos-rebuild switch --flake ${lib.escapeShellArg configRepoPath}#dawnstar "$@"
    '')
    (writeShellScriptBin "switch-vps" ''
      #!${bash}/bin/bash
      set -euo pipefail
      cd ${lib.escapeShellArg configRepoPath}
      exec ${pkgs.nixos-rebuild}/bin/nixos-rebuild switch --flake ${lib.escapeShellArg configRepoPath}#vps --target-host vps --build-host vps --sudo --ask-sudo-password "$@"
    '')
    (writeShellScriptBin "terminal" ''
      #!${bash}/bin/bash
      set -u

      if command -v ghostty >/dev/null 2>&1; then
        ghostty "$@" && exit 0
      fi

      if command -v foot >/dev/null 2>&1; then
        exec foot "$@"
      fi

      echo "No fallback terminal found (tried: ghostty, foot)" >&2
      exit 127
    '')
  ];
  environment.variables.TERMINAL = "terminal";

  programs.niri.enable = true;
  services.greetd = {
    enable = true;
    useTextGreeter = true;
    settings = {
      default_session = {
        command = "${pkgs.tuigreet}/bin/tuigreet --remember --time --cmd niri-session";
      };
    };
  };
  xdg.portal = {
    enable = true;
    extraPortals = with pkgs; [
      xdg-desktop-portal-wlr
      xdg-desktop-portal-gtk
    ];
  };

  homelab.router.enable = true;
  # N150 NICs (from scripts/print-nics.sh):
  # - enp4s0 60:be:b4:1b:1a:13 (WAN -> upstream router 192.168.0.0/24)
  # - enp1s0/enp2s0/enp3s0 (LAN -> 10.27.0.0/24 switch/AP)
  homelab.router.upstreamInterface = "enp4s0";
  homelab.router.upstreamAddress = "192.168.0.200/24";
  homelab.router.upstreamGateway = "192.168.0.1";
  homelab.router.lanInterfaces = ["enp1s0" "enp2s0" "enp3s0"];
  homelab.router.dhcp.enable = true;
  homelab.router.dhcp.staticLeases = [
    {
      # Avoid using "nas" here: with expand-hosts, dnsmasq publishes
      # nas.mundus.in for DHCP hostnames, which would override the
      # reverse-proxy DNS record for the NAS UI.
      hostname = "nas-lan";
      mac = "6c:bf:b5:03:99:57";
      address = "10.27.0.10";
    }
  ];
  homelab.router.dns.enable = true;
  homelab.router.dns.aRecords = [
    {
      name = "vps.mundus.in";
      address = "66.116.207.238";
    }
    {
      # Local dnsmasq is authoritative for mundus.in on Dawnstar, so publish
      # the Headscale canary endpoint here as well as via public Cloudflare DNS.
      name = "headscale.mundus.in";
      address = "66.116.207.238";
    }
  ];

  homelab.firewall.enable = true;
  # LocalSend defaults:
  # - UDP multicast discovery on 53317
  # - HTTP (TCP) transfers on 53317
  homelab.firewall.extraLanTcpPorts = [
    53317
    # Home Assistant -> Matter server websocket API.
    5580
    8200
  ];
  homelab.firewall.extraLanUdpPorts = [
    53317
    1900
  ];
  homelab.firewall.extraUpstreamTcpPorts = [
    53317
    8200
  ];
  homelab.firewall.extraUpstreamUdpPorts = [
    53317
    1900
  ];
  homelab.firewall.vpnCidr = "10.80.0.0/24";
  homelab.firewall.extraVpnTcpPorts = [
    80
    443
    # Non-default SSH for WireGuard/VPN clients.
    2222
    8200
  ];

  # Enable gpg-agent + pcscd so sops/gpg can use YubiKey-backed keys.
  homelab.gpgAgent.enable = true;

  homelab.deployd.enable = true;
  homelab.deployd.allowedFlakePaths = [
    "/etc/nixos"
    configRepoPath
  ];
  homelab.deployd.healthProfiles = [
    "base"
    "router"
    "ingress"
    "vpn"
    "services"
  ];
  homelab.deployd.verifyAttempts = 12;
  homelab.deployd.verifyPollIntervalSeconds = 10;

  homelab.controlPlane.enable = true;
  homelab.controlPlane.defaultFlake = configRepoPath;
  homelab.controlPlane.userManagedFile = "${configRepoPath}/homelab/user-managed.nix";
  homelab.controlPlane.publish.enable = true;
  homelab.controlPlane.publish.host = "control.mundus.in";
  homelab.controlPlane.publish.access = "lan+vpn";
  homelab.controlPlane.allowedLogUnits = lib.mkAfter ["homelab-mcp-readonly.service"];
  homelab.controlPlane.serviceLogs."homelab-mcp.mundus.in" = {
    kind = "app";
    access = "lan+vpn";
    unit = "homelab-mcp-readonly.service";
  };

  homelab.core.mcp.readOnly.enable = true;
  homelab.core.mcp.readOnly.allowedTools = [
    "get_status"
    "list_services"
    "list_secret_requests"
    "get_deployd_status"
    "get_deployd_health"
    "get_service_logs"
  ];
  homelab.core.mcp.readOnly.redactUpstreams = true;

  # Write-capable MCP facade for bounded extension proposals.
  # Published LAN-only for operator testing until auth/scopes are implemented and reviewed.
  homelab.core.mcp.extensions.enable = true;

  homelab.services.apps."homelab-mcp.mundus.in" = {
    access = "lan+vpn";
    upstream = "http://127.0.0.1:9091";
    websockets = false;
  };

  homelab.services.apps."homelab-mcp-extensions.mundus.in" = {
    access = "lan";
    upstream = "http://127.0.0.1:9092";
    websockets = false;
  };

  homelab.backups.enable = true;
  homelab.backups.exclude = [
    "${configRepoPath}/result"
    "${configRepoPath}/.direnv"
    "${configRepoPath}/bigrock-vps-config/temp"
  ];
  homelab.backups.items = {
    system-config = {
      label = "homelab flake checkout";
      paths = [configRepoPath];
      recoveryNotes = [
        "Restore the repo checkout first; it is the primary declarative source of truth for host rebuilds."
        "This path includes encrypted SOPS files and user-managed config fragments used during recovery."
      ];
    };

    ssh-access = {
      label = "tanmay SSH keys";
      paths = ["/home/tanmay/.ssh"];
      recoveryNotes = [
        "Restore SSH keys if this machine is also used as an operator workstation."
      ];
    };

    acme = {
      label = "acme certificates and account state";
      paths = ["/var/lib/acme"];
      recoveryNotes = [
        "Restoring /var/lib/acme avoids unnecessary certificate/account churn after host rebuilds."
      ];
    };
  };
  # Enable restic once a repository target and password secret are wired in.
  homelab.backups.restic.enable = false;

  homelab.neovim = {
    enable = true;
  };

  homelab.nas = {
    enable = true;
    shares = {
      data = {
        # Use the NAS LAN IP directly so mounts are independent of the UI/DNS
        # reverse-proxy record for nas.mundus.in.
        remote = "10.27.0.10:/Volume1/data";
        mountPoint = "/mnt/nas/data";
      };

      media = {
        remote = "10.27.0.10:/Volume3/media";
        mountPoint = "/mnt/nas/media";
        # Keep the music library mounted once first accessed so MiniDLNA does
        # not get torn down by the NAS automount idle timeout.
        options = ["x-systemd.idle-timeout=0"];
      };
    };
  };

  services.minidlna = {
    enable = true;
    settings = {
      friendly_name = "Dawnstar Music";
      media_dir = ["A,/mnt/nas/media/Music"];
      inotify = "yes";
      port = 8200;
      # Present the music navigation tree directly to DLNA clients so they see
      # Artists/Albums/Genres/Playlists without an extra top-level Music hop.
      root_container = "M";
      # Bind to both homelab LAN and upstream/home network so DLNA clients on
      # either side can fetch media. SSDP discovery is still link-local; if a
      # client cannot auto-discover it, add dawnstar manually at port 8200.
      network_interface = "br-lan,enp4s0";
    };
  };

  systemd.services.minidlna = lib.mkIf config.services.minidlna.enable {
    # Do not force the optional NAS mount during activation. When the NAS is
    # offline, starting MiniDLNA would otherwise trigger mnt-nas-media.mount and
    # make nixos-rebuild/deployd fail even though the mount is marked nofail.
    serviceConfig = {
      ExecCondition = "${pkgs.runtimeShell} -c 'grep -Eq \" /mnt/nas/media nfs[0-9]* \" /proc/mounts'";
      SupplementaryGroups = ["media_users"];
    };
  };

  systemd.services.nas-media-music-autostart = {
    description = "Start music services once the NAS media mount is available";
    # MiniDLNA/Music Assistant intentionally do not force the optional NAS mount
    # during activation/deploy. At boot, or after the NAS reconnects later, the
    # automount may be present without the NFS mount being active. Retry
    # out-of-band, touch the automount with a bounded timeout, and start the
    # music services only after NFS is mounted.
    serviceConfig = {
      Type = "oneshot";
      ExecStart = pkgs.writeShellScript "nas-media-music-autostart" ''
        set -u

        if ! ${pkgs.coreutils}/bin/timeout 20 ${pkgs.coreutils}/bin/ls /mnt/nas/media >/dev/null 2>&1; then
          echo "NAS media share is not reachable yet; will retry from timer"
          exit 0
        fi

        if ! grep -Eq " /mnt/nas/media nfs[0-9]* " /proc/mounts; then
          echo "NAS media share did not mount as NFS yet; will retry from timer"
          exit 0
        fi

        exec ${pkgs.systemd}/bin/systemctl start minidlna.service music-assistant.service
      '';
    };
  };

  systemd.timers.nas-media-music-autostart = {
    description = "Retry music service startup after NAS media automount";
    wantedBy = ["timers.target"];
    timerConfig = {
      OnBootSec = "2min";
      OnUnitInactiveSec = "5min";
      Unit = "nas-media-music-autostart.service";
    };
  };

  # Decrypt sops secrets using the host SSH key.
  sops.age.sshKeyPaths = ["/etc/ssh/ssh_host_ed25519_key"];

  systemd.tmpfiles.rules = lib.mkAfter [
    "d /home/tanmay/.ssh 0700 tanmay users -"
    "d /var/lib/wireguard 0700 root root -"
  ];

  # SSH private key for connecting to the VPS (stored encrypted via sops).
  sops.secrets.tanmay_ssh_keyless_entry_vps_private_key = {
    sopsFile = ../../secrets/trusted/ssh.yaml;
    key = "tanmay_ssh_keyless_entry_vps_private_key";
    owner = "tanmay";
    group = "users";
    mode = "0400";
    path = "/home/tanmay/.ssh/ssh-ed25519-keyless_entry_vps";
  };

  sops.secrets.dawnstar_wg0_private_key = lib.mkIf config.homelab.wireguard.enable {
    sopsFile = ../../secrets/trusted/wireguard.yaml;
    key = "dawnstar_wg0_private_key";
    owner = "root";
    group = "root";
    mode = "0400";
    path = "/var/lib/wireguard/wg0.key";
  };

  homelab.wireguard.enable = true;
  homelab.wireguard.interfaceName = "wg0";
  homelab.wireguard.address = ["10.80.0.2/24"];
  homelab.wireguard.listenPort = 51820;
  homelab.wireguard.privateKeyFile = "/var/lib/wireguard/wg0.key";
  homelab.wireguard.peers = [
    {
      publicKey = "2DCLtfnsr8EQCEUgODMU99KkzbHvORUQDbkeUB9lygg=";
      # VPS acts as a hub for roaming clients (e.g. iPhone at 10.80.0.3).
      allowedIPs = ["10.80.0.0/24"];
      endpoint = "66.116.207.238:51820";
      persistentKeepalive = 25;
    }
  ];

  # Headscale canary client. Keep WireGuard enabled as the rollback path, and
  # do not advertise LAN routes until route policy is reviewed separately.
  homelab.headscale.serverUrl = "https://headscale.mundus.in:8443";
  homelab.headscale.client = {
    enable = true;
    authKeyFile = "/run/secrets/headscale-dawnstar-preauth-key";
  };
  homelab.firewall.vpnCidrs = [
    "10.80.0.0/24"
    "100.64.0.0/10"
  ];
  homelab.firewall.vpnInterfaces = [
    "wg0"
    "tailscale0"
  ];

  homelab.secrets.enable = true;
  homelab.secrets.defaultSopsFile = ../../secrets/trusted/cloudflare.yaml;
  homelab.secrets.cloudflare.enable = true;
  homelab.secrets.homeAssistant.enable = true;

  homelab.netns.enable = true;
  # Nginx needs to listen on both upstream + LAN interfaces for port-forwarding,
  # so keep it in the host namespace.
  homelab.netns.runNginx = false;

  # HTTPS reverse proxy for homelab services (configure Cloudflare ACME creds
  # + email before enabling ACME).
  homelab.lanHttpsProxy.enable = true;
  homelab.lanHttpsProxy.acme.enable = true;
  homelab.lanHttpsProxy.acme.email = "12tanmayvijay@gmail.com";
  homelab.lanHttpsProxy.acme.dnsResolver = "1.1.1.1:53";
  homelab.lanHttpsProxy.publishDns.address = upstreamIp;

  # AI-managed services/packages live in `homelab/ai-managed-module.nix`.
  # Networking, firewall internals, and deployd protection stay in `core/interface.nix`.

  # LAN DNS publishing backing `homelab.core.publish`.
  # Public Cloudflare DNS is handled on the VPS via `services.cloudflare-ddns`,
  # so records point at the host that actually owns the public IP.
  # LAN DNS should point to the reverse proxy (dawnstar) IP that LAN+upstream clients can reach.
  homelab.serviceRegistry.lanDns.address = upstreamIp;

  services.home-assistant.config.automation = let
    motionLightAutomation = {
      id,
      alias,
      description,
      motionEntities,
      lightEntities,
      offMinutes,
    }: let
      offSeconds = offMinutes * 60;
      allMotionsOffForDelay = lib.concatMapStringsSep " and " (motionEntity: "(is_state('${motionEntity}', 'off') and (as_timestamp(now()) - as_timestamp(states['${motionEntity}'].last_changed) >= ${toString offSeconds}))") motionEntities;
    in {
      inherit id alias description;
      mode = "single";
      trigger =
        (map (motionEntity: {
            id = "motion_on";
            platform = "state";
            entity_id = motionEntity;
            to = "on";
          })
          motionEntities)
        ++ (map (motionEntity: {
            id = "motion_off_for_2m";
            platform = "state";
            entity_id = motionEntity;
            to = "off";
            "for".minutes = offMinutes;
          })
          motionEntities)
        ++ [
          {
            # Safety net: HA does not replay `for:` timers across reloads/restarts,
            # and lights may also be turned on manually. This reconciles stale-on
            # lights once per minute when all sensors have already been off long enough.
            id = "periodic_reconcile";
            platform = "time_pattern";
            minutes = "/1";
          }
        ];
      action = [
        {
          choose = [
            {
              conditions = [
                {
                  condition = "trigger";
                  id = "motion_on";
                }
                {
                  condition = "state";
                  entity_id = "input_boolean.sleep_mode";
                  state = "off";
                }
              ];
              sequence = [
                {
                  service = "switch.turn_on";
                  target.entity_id = lightEntities;
                }
              ];
            }
          ];
          default = [
            {
              condition = "template";
              value_template = "{{ ${allMotionsOffForDelay} }}";
            }
            {
              service = "switch.turn_off";
              target.entity_id = lightEntities;
            }
          ];
        }
      ];
    };
  in [
    (motionLightAutomation {
      id = "living_room_motion_lights";
      alias = "Living room motion lights";
      description = "Turn on LivingRoomZBMini when either living room motion sensor detects motion, then turn it off after 30 minutes without motion.";
      motionEntities = [
        "binary_sensor.tapo_t100_2_occupancy"
        "binary_sensor.motion_light_a_motion"
      ];
      lightEntities = ["switch.livingroomzbmini"];
      offMinutes = 30;
    })
    (motionLightAutomation {
      id = "kitchen_motion_lights";
      alias = "Kitchen motion lights";
      description = "Turn on kitchen bulb and tubelight on Tapo motion, then turn them off after 5 minutes without motion.";
      motionEntities = ["binary_sensor.tapo_t100_3_occupancy"];
      lightEntities = [
        "switch.kitchen_bulb"
        "switch.kitchen_tubelight"
      ];
      offMinutes = 5;
    })
    (motionLightAutomation {
      id = "garden_motion_lights";
      alias = "Garden motion lights";
      description = "Turn on GardenZBMini on Tapo motion sensor 4, then turn it off after 1 minute without motion.";
      motionEntities = ["binary_sensor.tapo_t100_4_occupancy"];
      lightEntities = ["switch.gardenzbmini"];
      offMinutes = 1;
    })
    (motionLightAutomation {
      id = "office_motion_lights";
      alias = "Office motion lights";
      description = "Turn on office tubelight, bulbs, and fan on office motion, then turn them off after 30 minutes without motion.";
      motionEntities = ["binary_sensor.office_motion"];
      lightEntities = [
        "switch.office_tubelight"
        "switch.office_bulbs"
        "switch.office_fan"
      ];
      offMinutes = 30;
    })
    {
      id = "disable_sleep_mode_morning";
      alias = "Disable sleep mode every morning";
      description = "Turn off sleep mode helper every day at 8 AM.";
      mode = "single";
      trigger = [
        {
          platform = "time";
          at = "08:00:00";
        }
      ];
      action = [
        {
          service = "input_boolean.turn_off";
          target.entity_id = ["input_boolean.sleep_mode"];
        }
      ];
    }
    {
      id = "door_hue_bulb_color";
      alias = "Door Hue bulb color";
      description = "When the Zigbee door sensor opens, turn on living room/garden switches and set Hue bulbs red; when it closes, set Hue bulbs white.";
      mode = "restart";
      trigger = [
        {
          id = "door_open";
          platform = "state";
          entity_id = "binary_sensor.door_sensor";
          to = "on";
        }
        {
          id = "door_closed";
          platform = "state";
          entity_id = "binary_sensor.door_sensor";
          to = "off";
        }
      ];
      action = [
        {
          service = "switch.turn_on";
          target.entity_id = [
            "switch.livingroomzbmini"
            "switch.gardenzbmini"
          ];
        }
        {
          service = "light.turn_on";
          target.entity_id = [
            "light.hue_bulb_1"
            "light.hue_bulb_garden"
          ];
        }
        {
          choose = [
            {
              conditions = [
                {
                  condition = "trigger";
                  id = "door_open";
                }
              ];
              sequence = [
                {
                  service = "shell_command.hue_bulb_1_red";
                }
                {
                  service = "shell_command.hue_bulb_garden_red";
                }
              ];
            }
            {
              conditions = [
                {
                  condition = "trigger";
                  id = "door_closed";
                }
              ];
              sequence = [
                {
                  service = "shell_command.hue_bulb_1_warm_white";
                }
                {
                  service = "shell_command.hue_bulb_garden_warm_white";
                }
              ];
            }
          ];
        }
      ];
    }
    {
      id = "play_meteora_on_nfc_scan";
      alias = "Play Meteora on NFC scan";
      description = "When the Meteora NFC tag is scanned, power on the Denon and play Linkin Park - Meteora from Dawnstar Music.";
      mode = "single";
      trigger = [
        {
          platform = "tag";
          tag_id = "742387cf-b72a-4bab-a727-51661871babc";
        }
      ];
      action = [
        {
          service = "shell_command.heos_play_meteora";
        }
      ];
    }
  ];

  systemd.services.ha-status-page = {
    description = "Small Home Assistant status page for key room entities";
    wantedBy = ["multi-user.target"];
    after = ["network-online.target" "home-assistant.service"];
    wants = ["network-online.target"];
    serviceConfig = {
      ExecStart = "${pkgs.python3}/bin/python ${haStatusServer}";
      Restart = "always";
      RestartSec = "5s";
      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectHome = true;
      ProtectSystem = "strict";
    };
  };

  # Home Assistant Matter needs the separate python-matter-server backend.
  # Keep it in the host namespace so it can use IPv6 link-local/mDNS on both
  # the homelab LAN (br-lan) and upstream Wi-Fi/router network (enp4s0).
  # In the HA UI, use Matter server URL: ws://${lanIp}:5580/ws
  services.matter-server = {
    enable = true;
    # Some certified devices (including reports for Tapo hubs) may have their
    # PAA root certificate in the Matter test-net DCL rather than the default
    # production DCL. This avoids commissioning failing with "PAA not found".
    extraArgs.enable-test-net-dcl = true;
  };

  # Zigbee switches paired to the Tasmota Zigbee Bridge Pro at tasmota.mundus.in.
  # The MQTT broker connection itself is configured in Home Assistant's MQTT
  # config entry (broker: 10.27.0.2, port: 1883); these are only the entities.
  services.home-assistant.config.input_boolean.sleep_mode = {
    name = "Sleep Mode";
    icon = "mdi:power-sleep";
  };

  services.home-assistant.config.mqtt = let
    tasmotaSwitch = {
      zigbeeName,
      displayName ? zigbeeName,
      uniqueId,
      endpoint ? 1,
      statePowerKey ? "Power",
      statusPowerKey ? statePowerKey,
    }: {
      name = displayName;
      unique_id = uniqueId;
      command_topic = "cmnd/sonoff_bridge/ZbSend";
      state_topic = "tele/sonoff_bridge/SENSOR";
      availability_topic = "tele/sonoff_bridge/LWT";
      payload_available = "Online";
      payload_not_available = "Offline";
      # Tasmota Zigbee accepted string ON/OFF with an explicit endpoint; numeric
      # 1/0 returned ZbSend=Done but did not change these devices reliably.
      payload_on = ''{"Device":"${zigbeeName}","Endpoint":${toString endpoint},"Send":{"Power":"ON"}}'';
      payload_off = ''{"Device":"${zigbeeName}","Endpoint":${toString endpoint},"Send":{"Power":"OFF"}}'';
      state_on = "ON";
      state_off = "OFF";
      value_template = ''
        {% set dev = value_json.ZbReceived.get('${zigbeeName}') if value_json.ZbReceived is defined else none %}
        {% if dev is not none and dev.Endpoint | int == ${toString endpoint} and dev.${statePowerKey} is defined %}
          {{ 'ON' if dev.${statePowerKey} | int == 1 else 'OFF' }}
        {% elif value_json.ZbStatus3 is defined and value_json.ZbStatus3[0].Name == '${zigbeeName}' %}
          {{ 'ON' if value_json.ZbStatus3[0].${statusPowerKey} | int == 1 else 'OFF' }}
        {% else %}
          {{ states('switch.${uniqueId}') | upper }}
        {% endif %}
      '';
    };

    tasmotaLight = {
      zigbeeName,
      displayName ? zigbeeName,
      uniqueId,
      endpoint ? 11,
    }: {
      name = displayName;
      unique_id = uniqueId;
      command_topic = "cmnd/sonoff_bridge/ZbSend";
      availability_topic = "tele/sonoff_bridge/LWT";
      payload_available = "Online";
      payload_not_available = "Offline";
      payload_on = ''{"Device":"${zigbeeName}","Endpoint":${toString endpoint},"Send":{"Power":"ON"}}'';
      payload_off = ''{"Device":"${zigbeeName}","Endpoint":${toString endpoint},"Send":{"Power":"OFF"}}'';
      optimistic = true;
    };

    tasmotaNumericSensor = {
      zigbeeName,
      displayName,
      uniqueId,
      key,
      deviceClass ? null,
      stateClass ? "measurement",
      unit ? null,
    }:
      {
        name = displayName;
        unique_id = uniqueId;
        state_topic = "tele/sonoff_bridge/SENSOR";
        availability_topic = "tele/sonoff_bridge/LWT";
        payload_available = "Online";
        payload_not_available = "Offline";
        value_template = ''
          {% set dev = value_json.ZbReceived.get('${zigbeeName}') if value_json.ZbReceived is defined else none %}
          {% if dev is not none and dev.${key} is defined %}
            {{ dev.${key} }}
          {% elif value_json.ZbStatus3 is defined and value_json.ZbStatus3[0].Name == '${zigbeeName}' and value_json.ZbStatus3[0].${key} is defined %}
            {{ value_json.ZbStatus3[0].${key} }}
          {% else %}
            {% set old = states('sensor.${uniqueId}') %}
            {{ old if is_number(old) else 0 }}
          {% endif %}
        '';
      }
      // lib.optionalAttrs (deviceClass != null) {device_class = deviceClass;}
      // lib.optionalAttrs (stateClass != null) {state_class = stateClass;}
      // lib.optionalAttrs (unit != null) {unit_of_measurement = unit;};

    tasmotaOccupancySensor = {
      zigbeeName,
      displayName,
      uniqueId,
      deviceClass ? "occupancy",
    }: {
      name = displayName;
      unique_id = uniqueId;
      device_class = deviceClass;
      state_topic = "tele/sonoff_bridge/SENSOR";
      availability_topic = "tele/sonoff_bridge/LWT";
      payload_available = "Online";
      payload_not_available = "Offline";
      payload_on = "ON";
      payload_off = "OFF";
      value_template = ''
        {% set dev = value_json.ZbReceived.get('${zigbeeName}') if value_json.ZbReceived is defined else none %}
        {% if dev is not none and dev.Occupancy is defined %}
          {{ 'ON' if dev.Occupancy | int == 1 else 'OFF' }}
        {% elif value_json.ZbStatus3 is defined and value_json.ZbStatus3[0].Name == '${zigbeeName}' and value_json.ZbStatus3[0].Occupancy is defined %}
          {{ 'ON' if value_json.ZbStatus3[0].Occupancy | int == 1 else 'OFF' }}
        {% else %}
          {{ states('binary_sensor.${uniqueId}') | upper }}
        {% endif %}
      '';
    };

    tasmotaDoorSensor = {
      zigbeeName,
      displayName,
      uniqueId,
    }: {
      name = displayName;
      unique_id = uniqueId;
      device_class = "door";
      state_topic = "tele/sonoff_bridge/SENSOR";
      availability_topic = "tele/sonoff_bridge/LWT";
      payload_available = "Online";
      payload_not_available = "Offline";
      payload_on = "ON";
      payload_off = "OFF";
      value_template = ''
        {% set dev = value_json.ZbReceived.get('${zigbeeName}') if value_json.ZbReceived is defined else none %}
        {% if dev is not none and dev.Contact is defined %}
          {{ 'ON' if dev.Contact | int == 1 else 'OFF' }}
        {% elif dev is not none and dev.ZoneStatusChange is defined %}
          {{ 'ON' if dev.ZoneStatusChange | int == 1 else 'OFF' }}
        {% elif dev is not none and dev.ZoneStatus is defined %}
          {{ 'ON' if dev.ZoneStatus | int % 2 == 1 else 'OFF' }}
        {% elif value_json.ZbStatus3 is defined and value_json.ZbStatus3[0].Name == '${zigbeeName}' and value_json.ZbStatus3[0].Contact is defined %}
          {{ 'ON' if value_json.ZbStatus3[0].Contact | int == 1 else 'OFF' }}
        {% elif value_json.ZbStatus3 is defined and value_json.ZbStatus3[0].Name == '${zigbeeName}' and value_json.ZbStatus3[0].ZoneStatus is defined %}
          {{ 'ON' if value_json.ZbStatus3[0].ZoneStatus | int % 2 == 1 else 'OFF' }}
        {% else %}
          {{ states('binary_sensor.${uniqueId}') | upper }}
        {% endif %}
      '';
    };
  in {
    switch = [
      (tasmotaSwitch {
        zigbeeName = "LivingRoomZBMini";
        uniqueId = "living_room_zbmini";
      })
      (tasmotaSwitch {
        zigbeeName = "GardenZBMini";
        uniqueId = "garden_zbmini";
      })
      (tasmotaSwitch {
        zigbeeName = "Kitchen";
        displayName = "Kitchen Bulb";
        uniqueId = "kitchen_bulb";
        endpoint = 1;
        statePowerKey = "Power";
      })
      (tasmotaSwitch {
        zigbeeName = "Kitchen";
        displayName = "Kitchen Tubelight";
        uniqueId = "kitchen_tubelight";
        endpoint = 2;
        statePowerKey = "Power";
        statusPowerKey = "Power2";
      })
      (tasmotaSwitch {
        zigbeeName = "Office";
        displayName = "Office Tubelight";
        uniqueId = "office_tubelight";
        endpoint = 1;
        statePowerKey = "Power";
      })
      (tasmotaSwitch {
        zigbeeName = "Office";
        displayName = "Office Bulbs";
        uniqueId = "office_bulbs";
        endpoint = 2;
        statePowerKey = "Power";
        statusPowerKey = "Power2";
      })
      (tasmotaSwitch {
        zigbeeName = "Office";
        displayName = "Office Fan";
        uniqueId = "office_fan";
        endpoint = 3;
        statePowerKey = "Power";
        statusPowerKey = "Power3";
      })
    ];

    light = [
      (tasmotaLight {
        zigbeeName = "HueBulb1";
        displayName = "Hue Bulb 1";
        uniqueId = "hue_bulb_1";
      })
      (tasmotaLight {
        zigbeeName = "HueBulbGarden";
        displayName = "Hue Bulb Garden";
        uniqueId = "hue_bulb_garden";
      })
      (tasmotaLight {
        zigbeeName = "HueBulbOffice";
        displayName = "Hue Bulb Office";
        uniqueId = "hue_bulb_office";
      })
    ];

    binary_sensor = [
      (tasmotaOccupancySensor {
        zigbeeName = "Motion_Light_A";
        displayName = "Motion Light A Motion";
        uniqueId = "motion_light_a_motion";
        deviceClass = "motion";
      })
      (tasmotaOccupancySensor {
        zigbeeName = "Office_Motion";
        displayName = "Office Motion";
        uniqueId = "office_motion";
        deviceClass = "motion";
      })
      (tasmotaOccupancySensor {
        zigbeeName = "Presence_Sensor";
        displayName = "Presence Sensor Occupancy";
        uniqueId = "presence_sensor_occupancy";
      })
      (tasmotaOccupancySensor {
        zigbeeName = "PresenceSensorOffice";
        displayName = "Office Presence Occupancy";
        uniqueId = "office_presence_occupancy";
      })
      (tasmotaDoorSensor {
        zigbeeName = "Door_Sensor";
        displayName = "Door Sensor";
        uniqueId = "door_sensor";
      })
    ];

    sensor = [
      (tasmotaNumericSensor {
        zigbeeName = "Light_Sensor_1";
        displayName = "Light Sensor 1 Illuminance";
        uniqueId = "light_sensor_1_illuminance";
        key = "Illuminance";
        deviceClass = "illuminance";
        unit = "lx";
      })
      (tasmotaNumericSensor {
        zigbeeName = "Light_Sensor_2";
        displayName = "Light Sensor 2 Illuminance";
        uniqueId = "light_sensor_2_illuminance";
        key = "Illuminance";
        deviceClass = "illuminance";
        unit = "lx";
      })
      (tasmotaNumericSensor {
        zigbeeName = "Motion_Light_A";
        displayName = "Motion Light A Illuminance";
        uniqueId = "motion_light_a_illuminance";
        key = "Illuminance";
        deviceClass = "illuminance";
        unit = "lx";
      })
      (tasmotaNumericSensor {
        zigbeeName = "Office_Motion";
        displayName = "Office Motion Illuminance";
        uniqueId = "office_motion_illuminance";
        key = "Illuminance";
        deviceClass = "illuminance";
        unit = "lx";
      })
    ];
  };

  services.home-assistant.extraComponents = [
    "command_line"
    "heos"
    "matter"
    "shell_command"
  ];
  services.home-assistant.config.heos.hosts = ["192.168.0.53"];
  services.home-assistant.config.shell_command.hue_bulb_1_red = toString hueBulb1RedScript;
  services.home-assistant.config.shell_command.hue_bulb_1_warm_white = toString hueBulb1WarmWhiteScript;
  services.home-assistant.config.shell_command.hue_bulb_garden_red = toString hueBulbGardenRedScript;
  services.home-assistant.config.shell_command.hue_bulb_garden_warm_white = toString hueBulbGardenWarmWhiteScript;
  services.home-assistant.config.shell_command.heos_play_meteora = toString heosPlayMeteoraScript;
  services.home-assistant.config.command_line = let
    climateStatusCommand = "${pkgs.curl}/bin/curl -fsS --max-time 8 'http://tasmota.mundus.in/cm?cmnd=ZbStatus3%200x755D'";
  in [
    {
      sensor = {
        name = "Climate Sensor Temperature";
        unique_id = "climate_sensor_temperature";
        command = climateStatusCommand;
        scan_interval = 300;
        device_class = "temperature";
        state_class = "measurement";
        unit_of_measurement = "°C";
        value_template = "{{ value_json.ZbStatus3[0].Temperature }}";
      };
    }
    {
      sensor = {
        name = "Climate Sensor Humidity";
        unique_id = "climate_sensor_humidity";
        command = climateStatusCommand;
        scan_interval = 300;
        device_class = "humidity";
        state_class = "measurement";
        unit_of_measurement = "%";
        value_template = "{{ value_json.ZbStatus3[0].Humidity }}";
      };
    }
  ];

  homelab.databases.postgresql = {
    enable = true;
    databases = [
      {
        name = "hass";
        owner = "hass";
      }
      {
        name = "wellness";
        owner = "wellness";
      }
    ];
    roles = [
      {
        name = "hass";
      }
      {
        name = "wellness";
      }
    ];
  };
}
