# ESP32 NFC Music Control: Denon Direct vs Music Assistant

## Goal

Use an ESP32 + NFC reader to trigger specific music or playlists on the homelab audio stack, and poll what is currently playing on the Denon DNP-800NE.

## Short recommendation

Prefer:

```text
ESP32 NFC reader
  -> small local HTTP API/proxy on dawnstar
  -> Music Assistant API
  -> Denon DNP-800NE via Music Assistant HEOS/DLNA provider
```

This keeps the ESP32 simple, avoids embedding a full Music Assistant token on-device, and centralizes playlist/tag mappings on `dawnstar`.

## Pros and cons

| Option | Pros | Cons |
|---|---|---|
| ESP32 -> Music Assistant API | One stable-ish control API for playlists, tracks, queues, and players; can target Denon through Music Assistant's HEOS/DLNA providers; can query player state/queue centrally; avoids implementing HEOS, DLNA, UPnP, or SOAP on the ESP32; easier to map NFC IDs to playlist/album/track URIs; reusable for future players, not just Denon | Requires Music Assistant to be running; ESP32 needs an MA token or a small trusted proxy; MA API/schema may change across versions; if MA loses connection to Denon, ESP32 playback control fails |
| ESP32 -> Denon directly | Fewer server dependencies; can work even if Music Assistant is down; direct state polling can be fast; useful for simple play/pause/volume/source commands if the Denon/HEOS API is stable | Denon control is fragmented across HEOS API, UPnP AVTransport, and model-specific behavior; selecting MiniDLNA playlists by name is harder; ESP32 must handle discovery/state parsing; more firmware complexity; tightly coupled to this Denon model; less reusable for other players |

## Recommended architecture

```text
NFC tag
  -> ESP32 reads tag ID
  -> ESP32 POSTs tag ID to dawnstar local proxy
  -> proxy maps tag ID to Music Assistant library/playlist URI
  -> proxy calls Music Assistant API
  -> Music Assistant controls Denon
```

Example proxy-facing API:

```http
POST /nfc/play
Content-Type: application/json

{"tag":"04-A1-B2-C3-D4"}
```

```http
GET /denon/status
```

## Why use a proxy instead of calling Music Assistant directly?

Benefits:

- Keeps the Music Assistant API token off the ESP32.
- Lets `dawnstar` own NFC tag -> playlist mappings.
- Allows changing Music Assistant URIs without reflashing ESP32 firmware.
- Can implement retries, logging, and fallback behavior centrally.
- Can expose a tiny purpose-built API instead of the full Music Assistant API.

## Suggested responsibilities

| Component | Responsibility |
|---|---|
| ESP32 | Read NFC tag, connect to LAN/Wi-Fi, send tag ID, optionally poll a simple status endpoint |
| Local proxy on dawnstar | Authenticate/allow ESP32, map NFC IDs to actions, call Music Assistant API, expose simplified playback status |
| Music Assistant | Resolve playlists/tracks/albums, manage queue, control Denon through HEOS/DLNA provider |
| MiniDLNA | Continue serving NAS music and playlists for Denon-native Music Server browsing |
| Denon DNP-800NE | Playback endpoint |

## Polling what is playing

Preferred polling source:

```text
ESP32 -> local proxy -> Music Assistant player state
```

Direct Denon polling is still useful as a fallback for simple state like power, volume, input, or transport state, but Music Assistant is better for queue/library metadata when playback was initiated through Music Assistant.

## Practical guidance

Use Music Assistant for:

- Play playlist by NFC tag
- Play album/track by NFC tag
- Queue management
- Multi-player future expansion
- Rich metadata/status

Use direct Denon/HEOS only for optional fallback or simple commands:

- Power
- Volume
- Mute
- Input/source
- Basic play/pause

## Security note

Avoid storing the full Music Assistant long-lived token on the ESP32 if possible. Store it on `dawnstar`, ideally as a SOPS-managed secret exposed at runtime, and have the ESP32 call a narrow local API instead.
