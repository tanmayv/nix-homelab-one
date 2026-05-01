#!/usr/bin/env python3
import json
import socket
import struct
import threading
import time
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
from urllib.parse import parse_qs, quote, urlsplit
from urllib.request import Request, urlopen

TASMOTA = "http://tasmota.mundus.in"
MQTT_HOST = "10.27.0.2"
MQTT_PORT = 1883
MQTT_TOPICS = ["tele/sonoff_bridge/#", "stat/sonoff_bridge/#"]
DEVICES = ["PresenceSensorOffice", "Presence_Sensor"]

state_lock = threading.Lock()
state = {
    "mqtt": {"connected": False, "lastMessageAt": None, "lastTopic": None, "error": None},
    "devices": {},
}


def pairs_to_obj(value):
    if isinstance(value, list):
        if all(isinstance(item, tuple) and len(item) == 2 for item in value):
            return {k: pairs_to_obj(v) for k, v in value}
        return [pairs_to_obj(item) for item in value]
    return value


def extract_zbinfo(text, device):
    # Tasmota's ZbInfo response contains duplicate JSON keys:
    # {"ZbInfo": {"Device": {...}}, "ZbInfo": "Done"}
    pairs = json.loads(text, object_pairs_hook=lambda p: p)
    for key, value in pairs:
        if key == "ZbInfo" and isinstance(value, list):
            info = pairs_to_obj(value)
            if device in info:
                return info[device]
            if len(info) == 1:
                return next(iter(info.values()))
    raise ValueError("No ZbInfo object found")


def fetch_zbinfo(device):
    target = f"{TASMOTA}/cm?cmnd={quote('ZbInfo ' + device)}"
    req = Request(target, headers={"User-Agent": "presence-occupancy-proxy"})
    with urlopen(req, timeout=10) as upstream:
        text = upstream.read().decode("utf-8", "replace")
    return extract_zbinfo(text, device)


def decoded_occupancy(device):
    if "Occupancy" in device:
        return bool(int(device["Occupancy"]))
    if "ZoneStatus" in device:
        return bool(int(device["ZoneStatus"]) & 1)
    return None


def update_device(name, patch, source):
    now = time.time()
    with state_lock:
        existing = state["devices"].get(name, {})
        old_events = existing.get("_events", [])
        old_changes = existing.get("_occupancyChanges", [])
        old_occupancy = decoded_occupancy(existing)
        merged = {**existing, **patch}
        new_occupancy = decoded_occupancy(merged)
        event = {
            "at": now,
            "source": source,
            "Occupancy": patch.get("Occupancy"),
            "ZoneStatus": patch.get("ZoneStatus"),
            "Reachable": patch.get("Reachable"),
            "LinkQuality": patch.get("LinkQuality"),
            "Device": patch.get("Device"),
            "raw": patch,
        }
        merged["_source"] = source
        merged["_updatedAt"] = now
        merged["_events"] = ([event] + old_events)[:5]
        if new_occupancy is not None and new_occupancy != old_occupancy:
            change = {
                "at": now,
                "source": source,
                "from": old_occupancy,
                "to": new_occupancy,
                "Occupancy": merged.get("Occupancy"),
                "ZoneStatus": merged.get("ZoneStatus"),
                "LinkQuality": merged.get("LinkQuality"),
            }
            merged["_occupancyChanges"] = ([change] + old_changes)[:5]
        else:
            merged["_occupancyChanges"] = old_changes[:5]
        state["devices"][name] = merged


def load_initial_state():
    for device in DEVICES:
        try:
            update_device(device, fetch_zbinfo(device), "http-zbinfo-initial")
            print(f"Initial {device}: ok", flush=True)
        except Exception as e:
            update_device(device, {"Name": device, "error": str(e)}, "http-zbinfo-initial-error")
            print(f"Initial {device}: {e}", flush=True)


def send_tasmota_command(command):
    target = f"{TASMOTA}/cm?cmnd={quote(command)}"
    req = Request(target, headers={"User-Agent": "presence-occupancy-proxy"})
    with urlopen(req, timeout=10) as upstream:
        return upstream.read().decode("utf-8", "replace")


def force_read_loop():
    while True:
        for device in DEVICES:
            try:
                command = f'ZbSend {{"Device":"{device}","Read":{{"Occupancy":true}}}}'
                result = send_tasmota_command(command)
                print(f"Force-read {device}: {result}", flush=True)
                time.sleep(0.5)
                update_device(device, fetch_zbinfo(device), "http-zbinfo-force-read-5s")
            except Exception as e:
                update_device(device, {"Name": device, "error": str(e)}, "http-zbinfo-force-read-error")
                print(f"Force-read {device} error: {e}", flush=True)
        time.sleep(20)


def mqtt_encode_len(n):
    out = b""
    while True:
        d = n % 128
        n //= 128
        if n:
            d |= 128
        out += bytes([d])
        if not n:
            return out


def mqtt_packet(packet_type, payload):
    return bytes([packet_type]) + mqtt_encode_len(len(payload)) + payload


def mqtt_str(s):
    b = s.encode()
    return struct.pack("!H", len(b)) + b


def mqtt_read_packet(sock):
    header = sock.recv(1)
    if not header:
        return None
    multiplier = 1
    remaining = 0
    while True:
        digit = sock.recv(1)[0]
        remaining += (digit & 127) * multiplier
        if not digit & 128:
            break
        multiplier *= 128
    data = b""
    while len(data) < remaining:
        chunk = sock.recv(remaining - len(data))
        if not chunk:
            break
        data += chunk
    return header[0], data


def mqtt_connect_and_subscribe():
    sock = socket.create_connection((MQTT_HOST, MQTT_PORT), timeout=10)
    sock.settimeout(70)

    client_id = f"presence-dashboard-{int(time.time())}"
    connect_payload = mqtt_str("MQTT") + bytes([4, 2]) + struct.pack("!H", 60) + mqtt_str(client_id)
    sock.sendall(mqtt_packet(0x10, connect_payload))
    packet = mqtt_read_packet(sock)
    if not packet or packet[0] != 0x20 or packet[1][1] != 0:
        raise RuntimeError(f"MQTT CONNACK failed: {packet!r}")

    subscribe_payload = struct.pack("!H", 1) + b"".join(mqtt_str(topic) + b"\x00" for topic in MQTT_TOPICS)
    sock.sendall(mqtt_packet(0x82, subscribe_payload))
    packet = mqtt_read_packet(sock)
    if not packet or packet[0] != 0x90:
        raise RuntimeError(f"MQTT SUBACK failed: {packet!r}")

    with state_lock:
        state["mqtt"].update({"connected": True, "error": None})
    print(f"MQTT connected to {MQTT_HOST}:{MQTT_PORT}, subscribed to {MQTT_TOPICS}", flush=True)
    return sock


def handle_mqtt_message(topic, message):
    now = time.time()
    with state_lock:
        state["mqtt"].update({"lastMessageAt": now, "lastTopic": topic, "error": None})

    try:
        payload = json.loads(message)
    except json.JSONDecodeError:
        return

    received = payload.get("ZbReceived")
    if not isinstance(received, dict):
        return

    for _addr, event in received.items():
        if not isinstance(event, dict):
            continue
        name = event.get("Name")
        device = event.get("Device")
        match = None
        if name in DEVICES:
            match = name
        else:
            with state_lock:
                for wanted, existing in state["devices"].items():
                    if device and existing.get("Device") == device:
                        match = wanted
                        break
        if match:
            update_device(match, event, f"mqtt:{topic}")
            print(f"MQTT update {match}: {event}", flush=True)


def mqtt_loop():
    while True:
        sock = None
        try:
            sock = mqtt_connect_and_subscribe()
            while True:
                packet = mqtt_read_packet(sock)
                if packet is None:
                    raise RuntimeError("MQTT socket closed")
                packet_type, data = packet
                kind = packet_type >> 4
                if kind == 3:  # PUBLISH QoS0
                    topic_len = struct.unpack("!H", data[:2])[0]
                    topic = data[2 : 2 + topic_len].decode("utf-8", "replace")
                    message = data[2 + topic_len :].decode("utf-8", "replace")
                    handle_mqtt_message(topic, message)
                elif kind == 13:  # PINGRESP
                    pass
        except Exception as e:
            with state_lock:
                state["mqtt"].update({"connected": False, "error": str(e)})
            print(f"MQTT error: {e}; retrying in 5s", flush=True)
            try:
                if sock:
                    sock.close()
            except Exception:
                pass
            time.sleep(5)


class Handler(SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Access-Control-Allow-Origin", "*")
        super().end_headers()

    def write_json(self, status, payload):
        body = json.dumps(payload).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/state":
            with state_lock:
                snapshot = json.loads(json.dumps(state))
            snapshot["now"] = time.time()
            self.write_json(200, snapshot)
            return

        if self.path.startswith("/zbinfo?"):
            query = parse_qs(urlsplit(self.path).query)
            device = query.get("device", [""])[0]
            if not device:
                self.write_json(400, {"error": "missing device"})
                return
            try:
                info = fetch_zbinfo(device)
                update_device(device, info, "http-zbinfo-manual")
                self.write_json(200, {"device": info})
            except Exception as e:
                self.write_json(502, {"error": str(e)})
            return

        if self.path.startswith("/force-read"):
            query = parse_qs(urlsplit(self.path).query)
            devices = query.get("device", DEVICES)
            results = {}
            for device in devices:
                command = f'ZbSend {{"Device":"{device}","Read":{{"Occupancy":true}}}}'
                try:
                    results[device] = send_tasmota_command(command)
                except Exception as e:
                    results[device] = {"error": str(e)}
            self.write_json(200, {"results": results})
            return

        if self.path.startswith("/cm?"):
            target = TASMOTA + self.path
            try:
                req = Request(target, headers={"User-Agent": "presence-occupancy-proxy"})
                with urlopen(req, timeout=10) as upstream:
                    body = upstream.read()
                    self.send_response(upstream.status)
                    self.send_header("Content-Type", upstream.headers.get("Content-Type", "application/json"))
                    self.send_header("Cache-Control", "no-store")
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)
            except Exception as e:
                self.write_json(502, {"error": str(e)})
            return

        if self.path == "/" or self.path.startswith("/presence-occupancy"):
            self.path = "/presence-occupancy.html"

        super().do_GET()


if __name__ == "__main__":
    load_initial_state()
    threading.Thread(target=mqtt_loop, daemon=True).start()
    threading.Thread(target=force_read_loop, daemon=True).start()
    server = ThreadingHTTPServer(("127.0.0.1", 8765), Handler)
    print("Serving http://127.0.0.1:8765/presence-occupancy.html", flush=True)
    server.serve_forever()
