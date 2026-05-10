# ESP32 NFC Music Player — firmware spec / AI agent prompt

Hand this whole document to a coding agent (Claude / Cursor / Copilot Chat) to
generate working firmware. The HTTP proxy this firmware talks to is already
deployed and tested at `http://nfc-player.mundus.in/` on the homelab LAN.

---

## Goal

Implement firmware for an **ESP32 + PN532 NFC reader** that scans NFC tags and
triggers music playback through an HTTP proxy on the home LAN. When it can't
reach the proxy (or has no Wi-Fi config yet), it falls back to an open Wi-Fi
access point with a configuration + debug web UI.

## Hardware

- **ESP32 dev board** (any WROOM-32 / WROVER variant)
- **PN532 NFC module** wired over I2C — defaults: `SDA=21`, `SCL=22`, optional
  `IRQ` and `RST`. Make pin assignments configurable via `#define` at the top
  of `main.cpp`.
- **3 momentary buttons** (to GND, internal pull-ups). Defaults:
  `BTN_PLAY_PAUSE=12`, `BTN_NEXT=14`, `BTN_PREV=27`.
- **One status LED** (single GPIO, not NeoPixel). Default: `LED_PIN=2`.

## Framework

- **PlatformIO**, Arduino framework
  - `platformio.ini` → `platform = espressif32`, `board = esp32dev`,
    `framework = arduino`
- Libraries (latest stable from PlatformIO registry):
  - `adafruit/Adafruit PN532` (NFC over I2C)
  - `bblanchon/ArduinoJson` (JSON)
  - Built-in: `WiFi.h`, `HTTPClient.h`, `WebServer.h`, `DNSServer.h`,
    `Preferences.h`, `Update.h`

Do NOT pull in WiFiManager — implement the AP/captive portal directly so the
behavior matches this spec exactly.

## Modes of operation

The device has three runtime states. Transition rules below.

```
            ┌──────────────────┐
            │      BOOT        │
            └────────┬─────────┘
                     │ load NVS config
       ┌─────────────┴───────────────┐
       │ has wifi_ssid + psk?        │
       │ has base_url + proxy_token? │
       └─────────────┬───────────────┘
            yes ─┐   │   ┌─ no
                 ▼       ▼
          ┌──────────────┐    ┌──────────────┐
          │  STA_TRYING  │    │  AP_FALLBACK │
          │  (Wi-Fi +    │    │  (open AP    │
          │   proxy)     │    │  esp32-nfc-  │
          └──────┬───────┘    │  player)     │
                 │            └──────┬───────┘
   pass health/ ─┤                   │
   scan check    │                   │ user submits config
                 ▼                   │ → save → reboot
          ┌──────────────┐           │
          │   STA_OK     │           │
          │   (normal    │           │
          │   operation) │           │
          └──────┬───────┘           │
                 │                   │
                 │  proxy unreachable
                 │  for ≥ 30 s OR
                 │  Wi-Fi drops > 60 s
                 ▼                   │
          ┌──────────────┐           │
          │  AP_FALLBACK │ ◄─────────┘
          └──────────────┘
```

State transitions:

- **BOOT → STA_TRYING**: NVS has `wifi_ssid`, `wifi_psk`, `base_url`, and
  `proxy_token`.
- **BOOT → AP_FALLBACK**: any of the four NVS keys above is missing.
- **STA_TRYING → STA_OK**: Wi-Fi associated AND `GET ${base_url}/health`
  returns 200 within 10 s.
- **STA_TRYING → AP_FALLBACK**: Wi-Fi fails to associate after 30 s of
  retries, OR `/health` keeps failing for 30 s.
- **STA_OK → AP_FALLBACK**: Wi-Fi disconnects and doesn't recover within
  60 s, OR 5 consecutive proxy requests fail with a network error.
- **AP_FALLBACK → reboot → BOOT**: user clicks "Save & restart" in the web
  UI, or "Reboot" button.

## AP_FALLBACK mode

When in this state:

- Bring up an **open** AP (no PSK) with **SSID `esp32-nfc-player`**.
- AP IP: `192.168.4.1` (default ESP32 SoftAP gateway).
- Run a DNS responder on UDP/53 that answers ALL queries with `192.168.4.1`
  (basic captive-portal DNS hijack — no NXDOMAIN handling needed).
- LED: slow blink (1 Hz) while in AP mode.
- Run a `WebServer` on port 80 with these routes:

| Method | Path | Purpose |
|---|---|---|
| GET | `/` | Config form (HTML) — see below |
| GET | `/wifi-scan` | JSON list of Wi-Fi APs nearby (RSSI sorted) |
| POST | `/save` | Save submitted form fields to NVS |
| POST | `/restart` | Reboot the device |
| GET | `/captive` | Simple "you are here" page for captive-portal probes |
| GET | `/generate_204` | Return 200 with Location to `/` (Android probe) |
| GET | `/hotspot-detect.html` | Return HTML page (Apple probe) |

### `/` config page (AP mode)

Single HTML page (inline CSS, no external assets — must work without internet).
Form fields:

| Field | Type | Notes |
|---|---|---|
| Wi-Fi SSID | dropdown populated from `/wifi-scan`, plus a "manual" text option | required |
| Wi-Fi password | password | required |
| Proxy base URL | text | default placeholder `http://nfc-player.mundus.in` |
| Proxy token | password | required, 64-char hex (don't enforce length client-side) |

Plus three buttons at the bottom:

- **Save & restart** → POST `/save` with the form body, then POST `/restart`
- **Save only** (do not reboot — allows reviewing settings page after) → POST `/save`
- **Reboot** → POST `/restart`

Show a status banner reflecting last action: "Saved.", "Rebooting in 1 s…",
"Failed to save: <reason>".

The page should also render the **current state**: whether each NVS key is
already present (mask the value — show only first 4 / last 4 chars for the
token), and the device's MAC address.

## STA_OK mode

- LED: solid on (or very slow heartbeat — every 5 s, 50 ms blink).
- Poll the PN532 every ~100 ms.
- Run a small HTTP debug server on port 80 (the device's LAN IP) — see below.

### NFC scan behavior

- On tag detection, format UID as uppercase hex, byte-separated with `-`:
  - 4-byte UID: `04-A1-B2-C3`
  - 7-byte UID: `04-A1-B2-C3-D4-E5-F6`
- Debounce: ignore same UID seen again within 3 s (so holding a tag doesn't
  spam).
- POST `${base_url}/scan` with header `X-Proxy-Token: ${proxy_token}`,
  `Content-Type: application/json`, body `{"tag_id":"<uid>"}`.
- On HTTP 200: 2× fast blink (success).
- On HTTP 4xx/5xx: 3× slow blink (error). Log status code + response body to
  Serial.
- On network error: 1× long blink. Increment a fail counter (used for the
  STA_OK → AP_FALLBACK transition above).

### Buttons

Polled with software debounce (~30 ms). On stable press (rising edge):

| Button | Endpoint |
|---|---|
| `BTN_PLAY_PAUSE` | `POST /control/play_pause` |
| `BTN_NEXT` | `POST /control/next` |
| `BTN_PREV` | `POST /control/previous` |

All with `X-Proxy-Token` header, empty body. Single fast blink on success,
slow blink on error (same pattern as scan).

### Debug HTTP server (STA_OK mode, on port 80)

Routes:

| Method | Path | Purpose |
|---|---|---|
| GET | `/` | Debug HTML page |
| POST | `/api/test/scan` | Trigger a `/scan` to the proxy with form-supplied tag ID |
| POST | `/api/test/control/<action>` | Trigger a `/control/<action>` to the proxy |
| GET | `/api/state` | JSON: current Wi-Fi RSSI, last scanned UID, last proxy status, NFC reader presence |
| POST | `/restart` | Reboot the device |
| POST | `/factory-reset` | Wipe NVS and reboot (returns to AP_FALLBACK) |

### `/` debug page (STA_OK mode)

Single HTML page with sections:

1. **Status panel** — auto-refresh every 2 s via `/api/state`:
   - Wi-Fi: SSID + RSSI + IP
   - Proxy base URL (read-only here — change requires AP mode)
   - Last scanned tag UID + timestamp
   - Last proxy response: status code + short body
   - PN532 detected: yes/no
2. **Manual scan tester** — text input for a tag ID + "Send /scan" button
   (POSTs to `/api/test/scan`, displays the proxy's response)
3. **Transport tester** — Play/Pause, Next, Previous, Stop buttons that POST
   to `/api/test/control/<action>`
4. **Danger zone** — Reboot and Factory reset buttons (the latter wipes NVS
   and forces AP mode on next boot, with a confirm dialog)

All the pages must be self-contained (inline CSS/JS, no external CDN).

## HTTP contract (server side, do not change)

Already implemented and live. Always send `X-Proxy-Token: <token>` header.

| Endpoint | Method | Body | Success |
|---|---|---|---|
| `/scan` | POST | `{"tag_id":"04-A1-B2-C3"}` | 200 + JSON `{"played":"...","player_id":"...","matched":{...}}` |
| `/control/play_pause` | POST | — | 200 + JSON `{"action":"play_pause","via":"ma"\|"heos"}` |
| `/control/next` | POST | — | 200 |
| `/control/previous` | POST | — | 200 |
| `/control/play` / `/control/pause` / `/control/stop` | POST | — | 200 |
| `/health` | GET | — | 200 + JSON `{"ma_ok":true,...}` |

Errors come back as `{"error":"..."}` with non-200 status.

## NVS / Preferences storage

Namespace: `nfc-player`. Keys:

| Key | Type | Notes |
|---|---|---|
| `wifi_ssid` | string | required for STA mode |
| `wifi_psk` | string | required for STA mode |
| `base_url` | string | e.g. `http://nfc-player.mundus.in` |
| `proxy_token` | string | 64-char hex; opaque |
| `device_name` | string | optional, for mDNS hostname |

Use `Preferences::begin("nfc-player", false)` and `getString()/putString()`.

## LED state machine

| State | Pattern |
|---|---|
| BOOT | LED on (steady) |
| STA_TRYING (Wi-Fi connecting) | Slow blink, 0.5 Hz |
| STA_TRYING (Wi-Fi up, probing proxy) | Fast blink, 4 Hz |
| STA_OK (idle) | Solid on, with 50 ms blink off every 5 s |
| Scan success | 2× fast (50 ms on/off) blink |
| Button success | 1× fast blink |
| Proxy/network error | 3× slow (200 ms) blink |
| AP_FALLBACK | Slow continuous blink, 1 Hz |
| OTA update in progress (future) | — (out of scope v1) |

## Acceptance criteria

- **First-boot UX**: fresh-flashed ESP32 with no NVS config → comes up as
  open AP `esp32-nfc-player` → I connect from my phone → captive portal
  opens automatically (or I browse to `http://192.168.4.1`) → I fill in
  Wi-Fi + proxy URL + token → click "Save & restart" → device reboots and
  joins my Wi-Fi.
- **Reconfiguration UX**: device loses Wi-Fi or proxy goes away for 30 s →
  device falls back to AP mode → I reconnect, change settings, save & restart.
- **Tag scan**: a known NFC tag held over the reader produces exactly one
  `POST /scan` to the proxy (within 200 ms of detection), LED double-blinks,
  and the corresponding music starts playing.
- **Buttons**: each button press produces exactly one corresponding
  `/control/*` POST, with debounce — no rapid fire.
- **Debug page**: `http://<device-ip>/` shows live status and lets me POST
  arbitrary `/scan` and `/control/*` requests for testing.
- **No crashes / no watchdog resets** under any of: Wi-Fi disconnect, proxy
  down, NFC reader unplugged at runtime, malformed tags, button mash.
- **Factory reset** wipes NVS and lands back in AP mode on next boot.
- All pages render without internet connectivity (no external CDN).

## Out of scope for v1 (do not implement)

- OTA firmware updates
- MQTT / Home Assistant discovery
- Deep-sleep / battery management
- HTTPS / TLS to the proxy (LAN-only deployment)
- NDEF parsing — we use raw UID, not NDEF records
- BLE
- Sound feedback (no buzzer)

## Deliverables

- `platformio.ini`
- `src/main.cpp` (or split into `WifiManager.cpp/.h`, `Nfc.cpp/.h`,
  `Buttons.cpp/.h`, `Api.cpp/.h`, `WebUi.cpp/.h`)
- `README.md` covering:
  - Wiring diagram (ASCII; PN532 + buttons + LED to ESP32 pins)
  - PlatformIO build & flash commands
  - First-boot config walkthrough (with screenshots placeholders if you can't
    render images, just describe the UI)
  - How to factory-reset
  - Troubleshooting: PN532 not detected, Wi-Fi won't connect, proxy 401, etc.

## Style / quality bar

- Single-responsibility modules; do not put everything in `main.cpp`.
- Use `delay()` sparingly; prefer non-blocking patterns with `millis()` for
  the main loop, blinking, and debouncing.
- Comments only where the *why* is non-obvious — don't narrate the *what*.
- No emojis in code or docs.
- Match the firmware's reliability target: it should run for weeks without
  reboot, recover from any transient failure, and never lock up after a
  network blip.
