#!/usr/bin/env python3
import json
import os
import re
import subprocess
import sys

CONFIG_DIR = os.path.expanduser("~/.config/quickshell")
ICONS_FILE = os.path.join(CONFIG_DIR, "bluetooth_icons.json")
CACHE_FILE = os.path.expanduser("~/.cache/quickshell/bluetooth_status.json")
MAC_DASH_RE = re.compile(r"^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$")


def load_user_icons():
    if os.path.exists(ICONS_FILE):
        try:
            with open(ICONS_FILE, "r") as f:
                return json.load(f)
        except Exception:
            pass
    return {}


def save_user_icon(mac, icon_type):
    os.makedirs(CONFIG_DIR, exist_ok=True)
    icons = load_user_icons()
    icons[mac] = icon_type
    try:
        with open(ICONS_FILE, "w") as f:
            json.dump(icons, f, indent=2)
    except Exception:
        pass


def infer_icon_type(name, hint=""):
    name_l = name.lower()
    hint_l = hint.lower()

    if "mouse" in name_l or "mouse" in hint_l:
        return "mouse"
    if "keyboard" in name_l or "keychron" in name_l or "keyboard" in hint_l:
        return "keyboard"
    if any(k in name_l for k in ["buds", "headset", "headphone", "tws", "airpod", "hp-", "ear"]) or any(h in hint_l for h in ["headset", "headphone"]):
        return "headphones"
    if any(k in name_l for k in ["speaker", "echo", "jbl", "sound", "go 3", "audio-card"]) or "audio-card" in hint_l:
        return "speaker"
    if any(k in name_l for k in ["controller", "xbox", "ps4", "ps5", "gamepad", "joystick"]) or "gaming" in hint_l:
        return "gamepad"
    return "device"


def _is_unnamed_device(name, mac):
    clean = (name or "").strip()
    if not clean:
        return True
    if clean.upper() == mac.upper() or clean.upper() == mac.replace(":", "-").upper():
        return True
    return bool(MAC_DASH_RE.match(clean))


def _get_state_dbus(user_icons):
    import dbus

    bus = dbus.SystemBus()
    mgr = dbus.Interface(bus.get_object("org.bluez", "/"), "org.freedesktop.DBus.ObjectManager")
    objs = mgr.GetManagedObjects()

    powered = False
    discovering = False
    for _, ifaces in objs.items():
        if "org.bluez.Adapter1" in ifaces:
            adapter = ifaces["org.bluez.Adapter1"]
            if bool(adapter.get("Powered", False)):
                powered = True
            if bool(adapter.get("Discovering", False)):
                discovering = True

    if not powered:
        return {"powered": False, "discovering": False, "devices": [], "discovered": [], "connected": None}

    devices = []
    discovered = []
    connected_device = None

    for _, ifaces in objs.items():
        if "org.bluez.Device1" not in ifaces:
            continue
        dev = ifaces["org.bluez.Device1"]
        mac = str(dev.get("Address", "")).strip()
        if not mac:
            continue

        name = str(dev.get("Name", "") or dev.get("Alias", "") or mac).strip()
        is_paired = bool(dev.get("Paired", False))
        is_conn = bool(dev.get("Connected", False))
        hint = str(dev.get("Icon", "") or "")
        rssi = int(dev["RSSI"]) if "RSSI" in dev else None

        battery = None
        if "org.bluez.Battery1" in ifaces:
            bat_iface = ifaces["org.bluez.Battery1"]
            if "Percentage" in bat_iface:
                battery = int(bat_iface["Percentage"])

        icon_type = user_icons.get(mac) or infer_icon_type(name, hint)

        entry = {
            "mac": mac,
            "name": name,
            "connected": is_conn,
            "battery": battery,
            "icon_type": icon_type,
            "rssi": rssi,
        }

        if is_paired or is_conn:
            devices.append(entry)
            if is_conn and not connected_device:
                connected_device = entry
        elif not _is_unnamed_device(name, mac) or bool(hint):
            discovered.append(entry)

    discovered.sort(
        key=lambda x: (
            0 if x["rssi"] is not None else 1,
            -(x["rssi"] if x["rssi"] is not None else -999),
            0 if x["icon_type"] != "device" else 1,
            x["name"].lower(),
        )
    )

    return {
        "powered": powered,
        "discovering": discovering,
        "devices": devices,
        "discovered": discovered,
        "connected": connected_device,
    }


def _get_state_bluetoothctl(user_icons):
    powered = False
    discovering = False
    try:
        res = subprocess.run(["bluetoothctl", "show"], capture_output=True, text=True, timeout=1.5)
        powered = "Powered: yes" in res.stdout
        discovering = "Discovering: yes" in res.stdout
    except Exception:
        pass

    if not powered:
        return {"powered": False, "discovering": False, "devices": [], "discovered": [], "connected": None}

    paired_macs = set()
    try:
        res = subprocess.run(["bluetoothctl", "devices", "Paired"], capture_output=True, text=True, timeout=1.5)
        for line in res.stdout.strip().split("\n"):
            parts = line.split(" ")
            if len(parts) >= 3 and parts[0] == "Device":
                paired_macs.add(parts[1])
    except Exception:
        pass

    all_devs = []
    try:
        res = subprocess.run(["bluetoothctl", "devices"], capture_output=True, text=True, timeout=1.5)
        for line in res.stdout.strip().split("\n"):
            parts = line.split(" ")
            if len(parts) >= 3 and parts[0] == "Device":
                all_devs.append({"mac": parts[1], "name": " ".join(parts[2:])})
    except Exception:
        pass

    devices = []
    discovered = []
    connected_device = None

    for d in all_devs:
        mac = d["mac"]
        name = d["name"]
        is_paired = mac in paired_macs
        if not is_paired and _is_unnamed_device(name, mac):
            continue

        is_conn = False
        battery = None
        hint = ""
        rssi = None

        try:
            info_res = subprocess.run(["bluetoothctl", "info", mac], capture_output=True, text=True, timeout=1.2)
            is_conn = "Connected: yes" in info_res.stdout
            m_bat = re.search(r"Battery Percentage:\s*0x[0-9a-fA-F]+\s*\((\d+)\)", info_res.stdout)
            if not m_bat:
                m_bat = re.search(r"Battery Percentage:\s*(\d+)", info_res.stdout)
            if m_bat:
                battery = int(m_bat.group(1))
            m_ico = re.search(r"Icon:\s*(\S+)", info_res.stdout)
            if m_ico:
                hint = m_ico.group(1)
            m_rssi = re.search(r"RSSI:\s*0x[0-9a-fA-F]+\s*\((-?\d+)\)", info_res.stdout)
            if m_rssi:
                rssi = int(m_rssi.group(1))
        except Exception:
            pass

        icon_type = user_icons.get(mac) or infer_icon_type(name, hint)
        entry = {
            "mac": mac,
            "name": name,
            "connected": is_conn,
            "battery": battery,
            "icon_type": icon_type,
            "rssi": rssi,
        }

        if is_paired or is_conn:
            devices.append(entry)
            if is_conn and not connected_device:
                connected_device = entry
        else:
            discovered.append(entry)

    discovered.sort(
        key=lambda x: (
            0 if x["rssi"] is not None else 1,
            -(x["rssi"] if x["rssi"] is not None else -999),
            0 if x["icon_type"] != "device" else 1,
            x["name"].lower(),
        )
    )

    return {
        "powered": powered,
        "discovering": discovering,
        "devices": devices,
        "discovered": discovered,
        "connected": connected_device,
    }


def get_bluetooth_state():
    user_icons = load_user_icons()
    try:
        data = _get_state_dbus(user_icons)
    except Exception:
        data = _get_state_bluetoothctl(user_icons)

    try:
        os.makedirs(os.path.dirname(CACHE_FILE), exist_ok=True)
        with open(CACHE_FILE + ".tmp", "w") as f:
            json.dump(data, f)
        os.replace(CACHE_FILE + ".tmp", CACHE_FILE)
    except Exception:
        pass

    return data


def pair_and_connect(mac):
    import dbus
    import dbus.mainloop.glib
    import dbus.service
    from gi.repository import GLib

    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    bus = dbus.SystemBus()

    mgr = dbus.Interface(bus.get_object("org.bluez", "/"), "org.freedesktop.DBus.ObjectManager")
    objs = mgr.GetManagedObjects()

    dev_path = None
    is_paired = False
    is_connected = False
    for path, ifaces in objs.items():
        if "org.bluez.Device1" in ifaces:
            d = ifaces["org.bluez.Device1"]
            if str(d.get("Address", "")).upper() == mac.upper():
                dev_path = path
                is_paired = bool(d.get("Paired", False))
                is_connected = bool(d.get("Connected", False))
                break

    if not dev_path:
        return {"success": False, "error": "Device not found in BlueZ"}

    agent_path = "/org/quickshell/bt/agent"

    class _NoInputAgent(dbus.service.Object):
        @dbus.service.method("org.bluez.Agent1", in_signature="", out_signature="")
        def Release(self):
            pass

        @dbus.service.method("org.bluez.Agent1", in_signature="o", out_signature="s")
        def RequestPinCode(self, device):
            return "0000"

        @dbus.service.method("org.bluez.Agent1", in_signature="os", out_signature="")
        def DisplayPinCode(self, device, pincode):
            pass

        @dbus.service.method("org.bluez.Agent1", in_signature="o", out_signature="u")
        def RequestPasskey(self, device):
            return dbus.UInt32(0)

        @dbus.service.method("org.bluez.Agent1", in_signature="ouq", out_signature="")
        def DisplayPasskey(self, device, passkey, entered):
            pass

        @dbus.service.method("org.bluez.Agent1", in_signature="ou", out_signature="")
        def RequestConfirmation(self, device, passkey):
            return

        @dbus.service.method("org.bluez.Agent1", in_signature="o", out_signature="")
        def RequestAuthorization(self, device):
            return

        @dbus.service.method("org.bluez.Agent1", in_signature="os", out_signature="")
        def AuthorizeService(self, device, uuid):
            return

        @dbus.service.method("org.bluez.Agent1", in_signature="", out_signature="")
        def Cancel(self):
            pass

    agent_mgr = dbus.Interface(bus.get_object("org.bluez", "/org/bluez"), "org.bluez.AgentManager1")
    agent = _NoInputAgent(bus, agent_path)
    registered = False
    try:
        try:
            agent_mgr.RegisterAgent(agent_path, "NoInputNoOutput")
            registered = True
            agent_mgr.RequestDefaultAgent(agent_path)
        except Exception:
            pass

        dev_obj = bus.get_object("org.bluez", dev_path)
        dev_iface = dbus.Interface(dev_obj, "org.bluez.Device1")
        props_iface = dbus.Interface(dev_obj, "org.freedesktop.DBus.Properties")

        def run_async(call_fn, timeout_ms=25000):
            loop = GLib.MainLoop()
            res = {"ok": False, "err": ""}

            def on_ok():
                res["ok"] = True
                loop.quit()

            def on_err(e):
                res["err"] = str(e)
                loop.quit()

            timer_id = GLib.timeout_add(timeout_ms, lambda: (on_err("Timed out"), False)[1])
            call_fn(reply_handler=on_ok, error_handler=on_err)
            loop.run()
            GLib.source_remove(timer_id) if not res["err"].startswith("Timed out") else None
            return res

        if not is_paired:
            pair_res = run_async(lambda **kw: dev_iface.Pair(timeout=22, **kw), timeout_ms=23000)
            if not pair_res["ok"] and "AlreadyExists" not in pair_res["err"]:
                # Some headphones auto-pair upon Connect(); try direct connect before failing.
                pass

        try:
            props_iface.Set("org.bluez.Device1", "Trusted", dbus.Boolean(True))
        except Exception:
            pass

        if not is_connected:
            conn_res = run_async(lambda **kw: dev_iface.Connect(timeout=20, **kw), timeout_ms=21000)
            if not conn_res["ok"]:
                return {"success": False, "mac": mac, "error": conn_res["err"]}

        return {"success": True, "mac": mac, "connected": True}
    finally:
        if registered:
            try:
                agent_mgr.UnregisterAgent(agent_path)
            except Exception:
                pass
        try:
            agent.remove_from_connection()
        except Exception:
            pass


def main():
    if len(sys.argv) >= 3 and sys.argv[1] == "set-icon":
        mac = sys.argv[2]
        icon_type = sys.argv[3] if len(sys.argv) >= 4 else "device"
        save_user_icon(mac, icon_type)
        print(json.dumps({"success": True, "mac": mac, "icon_type": icon_type}))
        return

    if len(sys.argv) >= 3 and sys.argv[1] == "pair-connect":
        mac = sys.argv[2]
        print(json.dumps(pair_and_connect(mac)))
        return

    data = get_bluetooth_state()
    print(json.dumps(data))


if __name__ == "__main__":
    main()
