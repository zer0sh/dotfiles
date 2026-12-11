#!/usr/bin/env python3
"""Event-driven (zero-polling) watcher for Bluetooth, UPower and USB device connections.
Prints one JSON object per line to stdout when a peripheral connects.
"""

import atexit
import ctypes
import json
import os
import re
import signal
import subprocess
import sys
import time

import dbus
import dbus.mainloop.glib
from gi.repository import GLib


RECENT_COOLDOWN_SEC = 5.0
_recent_events = {}
_pending_usb = {}
_udev_proc = None


def _norm_key(text):
    return re.sub(r"[^a-z0-9]", "", (text or "").lower())


def _should_emit(key):
    now = time.monotonic()
    # Prune stale keys opportunistically
    stale = [k for k, ts in _recent_events.items() if now - ts > RECENT_COOLDOWN_SEC * 2]
    for k in stale:
        del _recent_events[k]

    last = _recent_events.get(key)
    if last is not None and (now - last) < RECENT_COOLDOWN_SEC:
        return False
    _recent_events[key] = now
    return True


def _emit(app, summary, body):
    payload = {
        "app": app,
        "summary": summary,
        "body": body,
    }
    try:
        sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
        sys.stdout.flush()
    except BrokenPipeError:
        sys.exit(0)


def _read_sysfs(path):
    try:
        with open(path, "r", encoding="utf-8", errors="ignore") as f:
            return f.read().strip()
    except Exception:
        return ""


def _read_bt_device_info(bus, dev_path):
    try:
        mgr = dbus.Interface(bus.get_object("org.bluez", "/"), "org.freedesktop.DBus.ObjectManager")
        objs = mgr.GetManagedObjects()
        ifaces = objs.get(dev_path, {})
        dev = ifaces.get("org.bluez.Device1", {})
        if not bool(dev.get("Connected", False)):
            return None

        mac = str(dev.get("Address", "") or "").strip()
        name = str(dev.get("Name", "") or dev.get("Alias", "") or mac or "Bluetooth Device").strip()
        battery = None
        if "org.bluez.Battery1" in ifaces and "Percentage" in ifaces["org.bluez.Battery1"]:
            battery = int(ifaces["org.bluez.Battery1"]["Percentage"])
        return {"mac": mac, "name": name, "battery": battery}
    except Exception:
        return None


def main():
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    bus = dbus.SystemBus()
    loop = GLib.MainLoop()

    # ── 1. BlueZ D-Bus signal listener ─────────────────────────────────────────
    def on_bluez_props_changed(interface, changed, invalidated, path=None):
        if interface != "org.bluez.Device1":
            return
        if "Connected" not in changed:
            return

        if not bool(changed["Connected"]):
            def _ensure_audio_after_bt_disconnect():
                script = os.path.join(os.path.dirname(os.path.abspath(__file__)), "audio-manager.py")
                if os.path.exists(script):
                    try:
                        subprocess.Popen(
                            [sys.executable, script, "ensure-valid"],
                            stdout=subprocess.DEVNULL,
                            stderr=subprocess.DEVNULL,
                        )
                    except Exception:
                        pass
                return False

            GLib.timeout_add(800, _ensure_audio_after_bt_disconnect)
            return

        key = f"bt:{path}"
        if not _should_emit(key):
            return

        # Single one-shot delay so org.bluez.Battery1 has a moment to populate if supported
        def _dispatch_bt():
            info = _read_bt_device_info(bus, path)
            if info:
                # Also record name key so concurrent UPower/HID node doesn't double-notify
                _recent_events[f"dev:{_norm_key(info['name'])}"] = time.monotonic()
                body = f"Connected • Battery {info['battery']}%" if info["battery"] is not None else "Connected"
                _emit("Bluetooth", info["name"], body)
            return False

        GLib.timeout_add(900, _dispatch_bt)

    bus.add_signal_receiver(
        on_bluez_props_changed,
        dbus_interface="org.freedesktop.DBus.Properties",
        signal_name="PropertiesChanged",
        bus_name="org.bluez",
        path_keyword="path",
    )

    # ── 2. UPower D-Bus DeviceAdded signal (HID dongles, gamepads, stylus, UPS) ─
    def on_upower_device_added(dev_path):
        obj_str = str(dev_path or "")
        if (
            not obj_str
            or obj_str.endswith("/DisplayDevice")
            or "/line_power_" in obj_str
            or "/battery_BAT" in obj_str
            or "_dev_" in obj_str
            or "bluez" in obj_str.lower()
        ):
            return

        def _dispatch_upower():
            try:
                proxy = bus.get_object("org.freedesktop.UPower", obj_str)
                props = dbus.Interface(proxy, "org.freedesktop.DBus.Properties")
                all_p = props.GetAll("org.freedesktop.UPower.Device")
                if bool(all_p.get("PowerSupply", False)):
                    return False
                if not bool(all_p.get("IsPresent", True)):
                    return False

                model = str(all_p.get("Model", "") or "").strip()
                vendor = str(all_p.get("Vendor", "") or "").strip()
                name = model or vendor or "Wireless Device"
                if vendor and model and vendor.lower() not in model.lower():
                    name = f"{vendor} {model}"

                norm = _norm_key(name)
                if not _should_emit(f"dev:{norm}"):
                    return False

                # Cancel any pending generic USB notification for the same device
                for usb_key in list(_pending_usb.keys()):
                    usb_entry = _pending_usb.get(usb_key)
                    if usb_entry and (norm in usb_key or usb_key in norm):
                        usb_entry["cancelled"] = True

                has_bat = bool(all_p.get("HasHistory", False)) or ("Percentage" in all_p)
                pct = int(round(float(all_p["Percentage"]))) if has_bat and "Percentage" in all_p else None
                body = f"Connected • Battery {pct}%" if pct is not None else "Connected"
                _emit("Devices", name, body)
            except Exception:
                pass
            return False

        GLib.timeout_add(450, _dispatch_upower)

    bus.add_signal_receiver(
        on_upower_device_added,
        dbus_interface="org.freedesktop.UPower",
        signal_name="DeviceAdded",
        bus_name="org.freedesktop.UPower",
    )

    # ── 3. Kernel udev monitor for physical USB device insertions ──────────────
    def _set_pdeathsig():
        # Ensure kernel kills child udevadm immediately even if parent receives SIGKILL on reload
        try:
            libc = ctypes.CDLL("libc.so.6")
            libc.prctl(1, signal.SIGKILL)  # PR_SET_PDEATHSIG = 1
        except Exception:
            pass

    global _udev_proc
    _udev_proc = subprocess.Popen(
        ["udevadm", "monitor", "--udev", "--property", "--subsystem-match=usb"],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
        bufsize=1,
        preexec_fn=_set_pdeathsig,
    )

    def _cleanup():
        if _udev_proc and _udev_proc.poll() is None:
            try:
                _udev_proc.terminate()
            except Exception:
                pass

    atexit.register(_cleanup)
    signal.signal(signal.SIGTERM, lambda *_: loop.quit())
    signal.signal(signal.SIGINT, lambda *_: loop.quit())

    current_event = {}

    def _handle_usb_event(ev):
        if ev.get("ACTION") != "add" or ev.get("DEVTYPE") != "usb_device":
            return
        devpath = ev.get("DEVPATH", "")
        if not devpath:
            return

        sys_dir = "/sys" + devpath
        # Skip root/internal USB hubs (USB device class 09)
        if _read_sysfs(os.path.join(sys_dir, "bDeviceClass")) == "09":
            return

        prod = (
            _read_sysfs(os.path.join(sys_dir, "product"))
            or ev.get("ID_MODEL_FROM_DATABASE")
            or ev.get("ID_MODEL", "").replace("_", " ")
        ).strip()
        mfg = (
            _read_sysfs(os.path.join(sys_dir, "manufacturer"))
            or ev.get("ID_VENDOR_FROM_DATABASE")
            or ev.get("ID_VENDOR", "").replace("_", " ")
        ).strip()

        if mfg and prod and mfg.lower() not in prod.lower():
            display_name = f"{mfg} {prod}".strip()
        else:
            display_name = prod or mfg or "USB Device"

        norm = _norm_key(display_name) or _norm_key(devpath)
        token = {"cancelled": False}
        _pending_usb[norm] = token

        def _dispatch_usb():
            _pending_usb.pop(norm, None)
            if token["cancelled"]:
                return False
            if not _should_emit(f"dev:{norm}"):
                return False
            _emit("USB Device", display_name, "Device connected")
            return False

        # Brief one-shot window so UPower can upgrade battery-capable devices without double notify
        GLib.timeout_add(700, _dispatch_usb)

    def on_udev_readable(source, condition):
        if condition & GLib.IO_HUP:
            loop.quit()
            return False
        line = source.readline()
        if not line:
            return True
        stripped = line.strip()
        if stripped == "":
            if current_event:
                _handle_usb_event(current_event)
                current_event.clear()
        elif "=" in stripped:
            k, v = stripped.split("=", 1)
            current_event[k] = v
        return True

    GLib.io_add_watch(_udev_proc.stdout, GLib.IO_IN | GLib.IO_HUP, on_udev_readable)

    try:
        loop.run()
    finally:
        _cleanup()


if __name__ == "__main__":
    main()
