#!/usr/bin/env python3
"""
battery-info.py — Reads battery and power metrics from /sys/class/power_supply
and outputs a JSON object for Quickshell UI consumption.
"""

import glob
import json
import os
import re
import subprocess


def read_val(path, default=""):
    try:
        with open(path, "r") as f:
            return f.read().strip()
    except Exception:
        return default


def run_cmd(cmd, timeout=1.5):
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return res.stdout.strip()
    except Exception:
        return ""


def _infer_device_kind(name, icon_hint="", upower_kind=""):
    text = f"{name} {icon_hint} {upower_kind}".lower()
    if any(k in text for k in ["headset", "handsfree", "earbud", "buds", "airpod", "jbl", "maxell", "tws", "audio-headset"]):
        return "headphones"
    if any(k in text for k in ["headphone", "audio-headphones"]):
        return "headphones"
    if any(k in text for k in ["speaker", "echo", "soundbar"]):
        return "speaker"
    if any(k in text for k in ["mouse", "trackpad", "touchpad"]):
        return "mouse"
    if any(k in text for k in ["keyboard", "keychron"]):
        return "keyboard"
    if any(k in text for k in ["gaming", "gamepad", "controller", "xbox", "dualsense", "dualshock", "switch", "joystick"]):
        return "sports_esports"
    if any(k in text for k in ["tablet", "pen", "stylus", "wacom"]):
        return "stylus_note"
    if any(k in text for k in ["phone", "pda"]):
        return "smartphone"
    if any(k in text for k in ["ups"]):
        return "battery_charging_full"
    if "bluetooth" in text or "bluez" in text:
        return "bluetooth"
    return "devices_other"


def _normalize_key(name="", mac=""):
    if mac:
        return re.sub(r"[^a-f0-9]", "", mac.lower())
    return re.sub(r"[^a-z0-9]", "", name.lower())


def get_connected_devices():
    devices = []
    seen_keys = set()

    # 1. Universal UPower dump (covers HID++, BlueZ UPower, gamepads, Wacom, UPS)
    dump = run_cmd(["upower", "-d"], timeout=2.0)
    if dump:
        blocks = re.split(r"\n(?=Device:\s+)", dump.strip())
        for block in blocks:
            m_dev = re.search(r"^Device:\s+(\S+)", block, re.MULTILINE)
            if not m_dev:
                continue
            obj_path = m_dev.group(1).strip()
            if (
                obj_path.endswith("/DisplayDevice")
                or "/line_power_" in obj_path
                or "/battery_BAT" in obj_path
            ):
                continue

            m_ps = re.search(r"^\s*power supply:\s+(\S+)", block, re.MULTILINE)
            if m_ps and m_ps.group(1).lower() == "yes":
                continue

            m_present = re.search(r"^\s*present:\s+(\S+)", block, re.MULTILINE)
            if m_present and m_present.group(1).lower() == "no":
                continue

            m_pct = re.search(r"^\s*percentage:\s+(\d+(?:\.\d+)?)%", block, re.MULTILINE)
            if not m_pct:
                continue

            pct = max(0, min(100, round(float(m_pct.group(1)))))
            m_model = re.search(r"^\s*model:\s+(.+)$", block, re.MULTILINE)
            m_vendor = re.search(r"^\s*vendor:\s+(.+)$", block, re.MULTILINE)
            m_native = re.search(r"^\s*native-path:\s+(.+)$", block, re.MULTILINE)
            m_serial = re.search(r"^\s*serial:\s+(.+)$", block, re.MULTILINE)
            m_state = re.search(r"^\s*state:\s+(\S+)", block, re.MULTILINE)
            m_icon = re.search(r"^\s*icon-name:\s+'?([^'\n]+)'?", block, re.MULTILINE)

            model = m_model.group(1).strip() if m_model else ""
            vendor = m_vendor.group(1).strip() if m_vendor else ""
            native_path = m_native.group(1).strip() if m_native else ""
            serial = m_serial.group(1).strip() if m_serial else ""
            state = m_state.group(1).strip() if m_state else "unknown"
            icon_hint = m_icon.group(1).strip() if m_icon else ""

            # Extract UPower device type line (e.g., "  mouse", "  headset", "  keyboard")
            type_match = re.search(r"^\s{2}(mouse|keyboard|gaming-input|tablet|phone|headset|headphones|media-player|ups|battery|bluetooth)\s*$", block, re.MULTILINE)
            upower_kind = type_match.group(1) if type_match else ""

            display_name = model or (f"{vendor} Device".strip() if vendor else "") or os.path.basename(obj_path)
            if vendor and model and vendor.lower() not in model.lower():
                display_name = f"{vendor} {model}"

            mac_match = re.search(r"([0-9A-Fa-f]{2}(?:[:_][0-9A-Fa-f]{2}){5})", obj_path + " " + native_path + " " + serial)
            mac_key = _normalize_key(mac=mac_match.group(1)) if mac_match else ""
            name_key = _normalize_key(name=display_name)
            if mac_key:
                seen_keys.add(mac_key)
            if name_key:
                seen_keys.add(name_key)

            devices.append({
                "id": obj_path,
                "name": display_name,
                "percentage": pct,
                "state": state,
                "icon": _infer_device_kind(display_name, icon_hint, upower_kind),
                "source": "UPower",
            })

    # 2. Kernel /sys/class/power_supply/* with scope == "Device" (HID / gamepads / stylus fallback)
    for path in sorted(glob.glob("/sys/class/power_supply/*")):
        scope = read_val(f"{path}/scope", "")
        if scope != "Device":
            continue
        cap_raw = read_val(f"{path}/capacity", "")
        if not cap_raw.isdigit():
            continue
        pct = max(0, min(100, int(cap_raw)))
        model_name = read_val(f"{path}/model_name", "") or os.path.basename(path)
        manufacturer = read_val(f"{path}/manufacturer", "")
        display_name = f"{manufacturer} {model_name}".strip() if manufacturer and manufacturer.lower() not in model_name.lower() else model_name
        status_raw = read_val(f"{path}/status", "Unknown").lower()

        key_name = _normalize_key(name=display_name)
        mac_match = re.search(r"([0-9A-Fa-f]{2}(?:[:_-][0-9A-Fa-f]{2}){5})", os.path.basename(path))
        key_mac = _normalize_key(mac=mac_match.group(1)) if mac_match else ""
        if (key_mac and key_mac in seen_keys) or (key_name and key_name in seen_keys):
            continue
        if key_mac:
            seen_keys.add(key_mac)
        if key_name:
            seen_keys.add(key_name)

        devices.append({
            "id": path,
            "name": display_name,
            "percentage": pct,
            "state": status_raw,
            "icon": _infer_device_kind(display_name, os.path.basename(path)),
            "source": "Kernel HID",
        })

    # 3. BlueZ connected devices fallback (for BT audio devices not exported by UPower yet)
    bt_connected = run_cmd(["bluetoothctl", "devices", "Connected"], timeout=1.5)
    if bt_connected:
        for line in bt_connected.splitlines():
            m = re.match(r"Device\s+([0-9A-Fa-f:]+)\s+(.+)", line.strip())
            if not m:
                continue
            mac, bt_name = m.group(1), m.group(2).strip()
            mac_key = _normalize_key(mac=mac)
            name_key = _normalize_key(name=bt_name)
            if (mac_key and mac_key in seen_keys) or (name_key and name_key in seen_keys):
                continue

            info = run_cmd(["bluetoothctl", "info", mac], timeout=1.5)
            if not info:
                continue
            m_bat = re.search(r"Battery Percentage:\s+0x[0-9a-fA-F]+\s+\((\d+)\)", info)
            if not m_bat:
                continue

            pct = max(0, min(100, int(m_bat.group(1))))
            m_icon = re.search(r"Icon:\s+(\S+)", info)
            icon_hint = m_icon.group(1) if m_icon else ""
            if mac_key:
                seen_keys.add(mac_key)
            if name_key:
                seen_keys.add(name_key)

            devices.append({
                "id": f"bluez:{mac}",
                "name": bt_name,
                "percentage": pct,
                "state": "discharging",
                "icon": _infer_device_kind(bt_name, icon_hint, "bluetooth"),
                "source": "Bluetooth",
            })

    return devices

def get_battery_info():
    bat = "/sys/class/power_supply/BAT0"
    ac = "/sys/class/power_supply/AC/online"

    if not os.path.exists(bat):
        return {
            "available": False,
            "capacity": 100,
            "status": "AC",
            "ac_online": True,
            "connected_devices": get_connected_devices(),
        }

    try:
        capacity = int(read_val(f"{bat}/capacity", "0"))
    except ValueError:
        capacity = 0

    status = read_val(f"{bat}/status", "Unknown")

    try:
        energy_now = int(read_val(f"{bat}/energy_now", "0"))
    except ValueError:
        energy_now = 0

    try:
        energy_full = int(read_val(f"{bat}/energy_full", "0"))
    except ValueError:
        energy_full = 0

    try:
        energy_design = int(read_val(f"{bat}/energy_full_design", "0"))
    except ValueError:
        energy_design = 0

    try:
        power_now = int(read_val(f"{bat}/power_now", "0"))
    except ValueError:
        power_now = 0

    try:
        voltage_now = int(read_val(f"{bat}/voltage_now", "0"))
    except ValueError:
        voltage_now = 0

    try:
        cycles = int(read_val(f"{bat}/cycle_count", "0"))
    except ValueError:
        cycles = 0

    tech = read_val(f"{bat}/technology", "Li-poly")
    threshold = read_val(f"{bat}/charge_control_end_threshold", "")
    ac_online = read_val(ac, "0") == "1"

    health = round((energy_full / energy_design * 100), 1) if energy_design > 0 else 100
    power_w = round(power_now / 1e6, 1)
    voltage_v = round(voltage_now / 1e6, 2)
    wh_now = round(energy_now / 1e6, 1)
    wh_full = round(energy_full / 1e6, 1)
    wh_design = round(energy_design / 1e6, 1)

    time_min = 0
    if power_now > 0:
        if status == "Discharging":
            time_min = round((energy_now / power_now) * 60)
        elif status == "Charging" and energy_full > energy_now:
            time_min = round(((energy_full - energy_now) / power_now) * 60)

    return {
        "available": True,
        "capacity": capacity,
        "status": status,
        "ac_online": ac_online,
        "energy_now_wh": wh_now,
        "energy_full_wh": wh_full,
        "energy_design_wh": wh_design,
        "power_w": power_w,
        "voltage_v": voltage_v,
        "cycles": cycles,
        "technology": tech,
        "threshold": threshold,
        "health_percent": health,
        "time_remaining_min": time_min,
        "connected_devices": get_connected_devices(),
    }

if __name__ == "__main__":
    print(json.dumps(get_battery_info()))
