#!/usr/bin/env python3
import json
import os
import re
import subprocess
import sys
import time

CACHE_DIR = os.path.expanduser("~/.cache/quickshell")
CACHE_FILE = os.path.join(CACHE_DIR, "audio_status.json")


def run_cmd(cmd, timeout=2.0):
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return res.stdout.strip()
    except Exception:
        return ""


def get_default_sink():
    out = run_cmd(["pactl", "get-default-sink"])
    return out.strip() if out else ""


def get_default_source():
    out = run_cmd(["pactl", "get-default-source"])
    return out.strip() if out else ""


def parse_volume_percent(vol_dict):
    if not vol_dict or not isinstance(vol_dict, dict):
        return 0
    channels = list(vol_dict.values())
    if not channels:
        return 0
    pcts = []
    for ch in channels:
        if isinstance(ch, dict) and "value_percent" in ch:
            pct_str = ch["value_percent"].replace("%", "").strip()
            try:
                pcts.append(int(pct_str))
            except ValueError:
                pass
    return int(sum(pcts) / len(pcts)) if pcts else 0


def infer_sink_icon(name, desc, nick):
    text = f"{name} {desc} {nick}".lower()
    if any(k in text for k in ["headphone", "headset", "earphones", "buds"]):
        return "headphones"
    if any(k in text for k in ["hdmi", "displayport", "dp-", "pro-output"]):
        return "tv"
    if any(k in text for k in ["bluetooth", "bluez"]):
        return "headphones"
    if any(k in text for k in ["usb", "dac"]):
        return "speaker"
    return "speaker"


def infer_sink_label(sink):
    props = sink.get("properties", {})
    nick = props.get("node.nick", "").strip()
    desc = sink.get("description", "").strip()
    dev_desc = props.get("device.description", "").strip()
    name = sink.get("name", "")

    # Clean HDMI tags
    if nick.startswith("HDMI") or "HDMI" in nick:
        return f"{nick} ({dev_desc})" if dev_desc else nick
    if desc:
        return desc
    if dev_desc:
        return dev_desc
    return name


def infer_source_icon(name, desc, nick, is_monitor):
    if is_monitor:
        return "graphic_eq"
    text = f"{name} {desc} {nick}".lower()
    if any(k in text for k in ["headset", "buds"]):
        return "headset_mic"
    return "mic"


def infer_source_label(source, is_monitor):
    props = source.get("properties", {})
    nick = props.get("node.nick", "").strip()
    desc = source.get("description", "").strip()
    dev_desc = props.get("device.description", "").strip()
    name = source.get("name", "")

    if is_monitor:
        base = desc.replace("Monitor of ", "").strip()
        return f"Monitor: {base}"
    if nick:
        return nick
    if desc:
        return desc
    if dev_desc:
        return dev_desc
    return name


def infer_app_icon(app_name, binary):
    text = f"{app_name} {binary}".lower()
    if "spotify" in text:
        return "music_note"
    if any(b in text for b in ["firefox", "zen", "chrome", "chromium", "brave", "edge"]):
        return "language"
    if any(g in text for g in ["steam", "game", "retroarch", "heroic"]):
        return "videogame_asset"
    if any(m in text for m in ["mpv", "vlc", "celluloid", "video"]):
        return "movie"
    if any(c in text for c in ["discord", "telegram", "slack", "signal"]):
        return "chat"
    if "fluidsynth" in text or "midi" in text:
        return "piano"
    return "volume_up"


def get_audio_state():
    def_sink = get_default_sink()
    def_source = get_default_source()

    sinks_raw = []
    sources_raw = []
    inputs_raw = []

    try:
        raw = run_cmd(["pactl", "-f", "json", "list", "sinks"])
        if raw:
            sinks_raw = json.loads(raw)
    except Exception:
        pass

    try:
        raw = run_cmd(["pactl", "-f", "json", "list", "sources"])
        if raw:
            sources_raw = json.loads(raw)
    except Exception:
        pass

    try:
        raw = run_cmd(["pactl", "-f", "json", "list", "sink-inputs"])
        if raw:
            inputs_raw = json.loads(raw)
    except Exception:
        pass

    # Sinks (Outputs)
    sinks = []
    for s in sinks_raw:
        name = s.get("name", "")
        props = s.get("properties", {})
        nick = props.get("node.nick", "")
        desc = s.get("description", "")
        label = infer_sink_label(s)
        icon = infer_sink_icon(name, desc, nick)
        vol_pct = parse_volume_percent(s.get("volume"))
        muted = bool(s.get("mute", False))
        is_default = (name == def_sink)

        sinks.append({
            "id": s.get("index", 0),
            "name": name,
            "label": label,
            "description": desc,
            "nick": nick,
            "volume": vol_pct,
            "muted": muted,
            "isDefault": is_default,
            "state": s.get("state", "IDLE"),
            "icon": icon,
            "type": "output"
        })

    # Sources (Inputs)
    sources = []
    for src in sources_raw:
        name = src.get("name", "")
        props = src.get("properties", {})
        dev_class = props.get("device.class", "")
        is_monitor = (name.endswith(".monitor") or dev_class == "monitor")
        nick = props.get("node.nick", "")
        desc = src.get("description", "")
        label = infer_source_label(src, is_monitor)
        icon = infer_source_icon(name, desc, nick, is_monitor)
        vol_pct = parse_volume_percent(src.get("volume"))
        muted = bool(src.get("mute", False))
        is_default = (name == def_source)

        sources.append({
            "id": src.get("index", 0),
            "name": name,
            "label": label,
            "description": desc,
            "nick": nick,
            "volume": vol_pct,
            "muted": muted,
            "isDefault": is_default,
            "isMonitor": is_monitor,
            "state": src.get("state", "IDLE"),
            "icon": icon,
            "type": "input"
        })

    # Place real microphone sources before loopback monitors without jumping order on default changes.
    sources.sort(key=lambda s: (1 if s.get("isMonitor") else 0, s.get("id", 0)))

    # Sink inputs (Application streams)
    apps = []
    for inp in inputs_raw:
        idx = inp.get("index", 0)
        props = inp.get("properties", {})
        app_name = props.get("application.name") or props.get("media.name") or "Application"
        binary = props.get("application.process.binary", "")
        media_name = props.get("media.name", "")
        vol_pct = parse_volume_percent(inp.get("volume"))
        muted = bool(inp.get("mute", False))
        sink_idx = inp.get("sink", 0)
        icon = infer_app_icon(app_name, binary)

        apps.append({
            "id": idx,
            "name": app_name,
            "title": media_name,
            "binary": binary,
            "sinkId": sink_idx,
            "volume": vol_pct,
            "muted": muted,
            "corked": bool(inp.get("corked", False)),
            "icon": icon
        })

    state = {
        "defaultSink": def_sink,
        "defaultSource": def_source,
        "sinks": sinks,
        "sources": sources,
        "apps": apps
    }

    # Cache result
    try:
        os.makedirs(CACHE_DIR, exist_ok=True)
        with open(CACHE_FILE, "w") as f:
            json.dump(state, f, indent=2)
    except Exception:
        pass

    return state


def _node_priority(raw_node):
    props = raw_node.get("properties", {})
    try:
        return int(props.get("priority.session", 0) or 0)
    except (ValueError, TypeError):
        return 0


def _has_available_port(raw_node):
    for port in raw_node.get("ports", []):
        if port.get("availability") == "available":
            return True
    return False


def _has_any_port(raw_node):
    return len(raw_node.get("ports", [])) > 0


def _ensure_analog_hifi_profiles():
    try:
        cards_raw = json.loads(run_cmd(["pactl", "-f", "json", "list", "cards"]) or "[]")
    except Exception:
        return

    for c in cards_raw:
        cname = c.get("name", "")
        if not cname.startswith("alsa_card."):
            continue
        active = c.get("active_profile", "")
        profiles = c.get("profiles", {}) or {}
        if not isinstance(profiles, dict):
            continue
        # Prefer Speaker/Mic HiFi profile over 'off' or 'pro-audio' on analog codecs
        preferred = None
        for candidate in profiles.keys():
            if "Speaker" in candidate and "HiFi" in candidate:
                preferred = candidate
                break
        if preferred and active in ("off", "pro-audio", ""):
            run_cmd(["pactl", "set-card-profile", cname, preferred])


def _sink_percent(name):
    out = run_cmd(["pactl", "get-sink-volume", name])
    match = re.search(r"(\d+)%", out)
    return int(match.group(1)) if match else 0


def _unmute_output(name, floor=30):
    # A muted or 0% sink is the most common reason "there is no sound".
    if not name:
        return
    run_cmd(["pactl", "set-sink-mute", name, "0"])
    if _sink_percent(name) < floor:
        run_cmd(["pactl", "set-sink-volume", name, f"{floor}%"])


def _wait_for_default_sink(timeout=8.0):
    deadline = time.time() + timeout
    saw_sink = False
    mic_deadline = None
    while time.time() < deadline:
        sink = get_default_sink()
        if sink and "auto_null" not in sink:
            if not saw_sink:
                saw_sink = True
                mic_deadline = min(deadline, time.time() + 2.5)
            try:
                sources_raw = json.loads(run_cmd(["pactl", "-f", "json", "list", "sources"]) or "[]")
                has_real_mic = any(
                    not s.get("name", "").endswith(".monitor")
                    and s.get("properties", {}).get("device.class", "") != "monitor"
                    for s in sources_raw
                )
                if has_real_mic:
                    return sink
            except Exception:
                pass
            if mic_deadline and time.time() >= mic_deadline:
                return sink
        time.sleep(0.2)
    return get_default_sink()


def restart_audio_stack():
    # A wedged ALSA/HDMI node keeps reporting RUNNING while producing silence.
    # Restarting the whole user stack is the only reliable cure.
    run_cmd(
        [
            "systemctl", "--user", "restart",
            "wireplumber.service",
            "pipewire.service",
            "pipewire-pulse.service",
        ],
        timeout=20.0,
    )
    return _wait_for_default_sink()


def reset_audio():
    restart_audio_stack()
    state = restore_system_defaults()
    _unmute_output(state.get("defaultSink", ""))
    state = get_audio_state()
    return state


def restore_system_defaults():
    # Ensure analog ALSA cards aren't stuck in 'off' before WirePlumber re-evaluates.

    _ensure_analog_hifi_profiles()

    # Clear forced WirePlumber user defaults so the OS priority router re-evaluates.
    run_cmd(["wpctl", "clear-default"])

    try:
        sinks_raw = json.loads(run_cmd(["pactl", "-f", "json", "list", "sinks"]) or "[]")
    except Exception:
        sinks_raw = []

    try:
        sources_raw = json.loads(run_cmd(["pactl", "-f", "json", "list", "sources"]) or "[]")
    except Exception:
        sources_raw = []

    def_sink = get_default_sink()
    real_sinks = [s for s in sinks_raw if s.get("name", "") != "auto_null"]
    def_sink_raw = next((s for s in real_sinks if s.get("name") == def_sink), None)

    # Guard against unported GPU pro-audio HDMI nodes hijacking default speaker output.
    def _sink_score(s):
        name = s.get("name", "")
        is_pro_hdmi = ("pro-output" in name and not _has_any_port(s))
        is_bluez = "bluez_output" in name
        is_usb = "usb" in name.lower()
        is_speaker_or_hp = ("Speaker" in name or "Headphones" in name or "analog" in name)
        return (
            1 if _has_available_port(s) else 0,
            0 if is_pro_hdmi else 1,
            1 if (is_bluez or is_usb or is_speaker_or_hp) else 0,
            _node_priority(s),
        )

    if real_sinks:
        needs_sink_fix = (
            def_sink_raw is None
            or ("pro-output" in def_sink and not _has_any_port(def_sink_raw))
        )
        if needs_sink_fix:
            best_sink = max(real_sinks, key=_sink_score)
            if best_sink.get("name"):
                run_cmd(["pactl", "set-default-sink", best_sink["name"]])

    def_source = get_default_source()
    real_mics = [
        src for src in sources_raw
        if not src.get("name", "").endswith(".monitor")
        and src.get("properties", {}).get("device.class", "") != "monitor"
    ]
    if real_mics and (not def_source or not any(m.get("name") == def_source for m in real_mics)):
        best_mic = max(
            real_mics,
            key=lambda s: (1 if _has_available_port(s) else 0, _node_priority(s)),
        )
        if best_mic.get("name"):
            run_cmd(["pactl", "set-default-source", best_mic["name"]])

    return get_audio_state()


def main():
    if len(sys.argv) < 2 or sys.argv[1] == "status":
        state = get_audio_state()
        print(json.dumps(state))
        return

    cmd = sys.argv[1]

    if cmd == "reset":
        try:
            state = reset_audio()
            print(json.dumps({"ok": True, "action": "reset", "state": state}))
        except Exception as exc:
            print(json.dumps({"ok": False, "action": "reset", "error": str(exc)}))
        return

    if cmd == "restore-default":
        state = restore_system_defaults()
        print(json.dumps({"ok": True, "action": "restore-default", "state": state}))
        return

    if cmd == "ensure-valid":
        def_sink = get_default_sink()
        def_source = get_default_source()
        try:
            sinks_raw = json.loads(run_cmd(["pactl", "-f", "json", "list", "sinks"]) or "[]")
        except Exception:
            sinks_raw = []
        try:
            sources_raw = json.loads(run_cmd(["pactl", "-f", "json", "list", "sources"]) or "[]")
        except Exception:
            sources_raw = []

        def_sink_raw = next((s for s in sinks_raw if s.get("name") == def_sink), None)
        bad_sink = (
            not def_sink
            or def_sink == "auto_null"
            or def_sink_raw is None
            or ("pro-output" in def_sink and not _has_any_port(def_sink_raw))
        )
        real_mics = [
            src for src in sources_raw
            if not src.get("name", "").endswith(".monitor")
            and src.get("properties", {}).get("device.class", "") != "monitor"
        ]
        bad_source = bool(real_mics) and (
            not def_source or not any(m.get("name") == def_source for m in real_mics)
        )
        if bad_sink or bad_source:
            state = restore_system_defaults()
            print(json.dumps({"ok": True, "action": "ensure-valid", "fixed": True, "state": state}))
        else:
            print(json.dumps({"ok": True, "action": "ensure-valid", "fixed": False}))
        return

    if cmd == "set-sink" and len(sys.argv) >= 3:
        target = sys.argv[2]
        run_cmd(["pactl", "set-default-sink", target])
        print(json.dumps({"ok": True, "action": "set-sink", "target": target}))
        return

    if cmd == "set-source" and len(sys.argv) >= 3:
        target = sys.argv[2]
        run_cmd(["pactl", "set-default-source", target])
        print(json.dumps({"ok": True, "action": "set-source", "target": target}))
        return

    if cmd == "sink-volume" and len(sys.argv) >= 4:
        target = sys.argv[2]
        val = int(sys.argv[3])
        clamped = max(0, min(100, val))
        run_cmd(["pactl", "set-sink-volume", target, f"{clamped}%"])
        print(json.dumps({"ok": True, "action": "sink-volume", "target": target, "value": clamped}))
        return

    if cmd == "sink-mute" and len(sys.argv) >= 3:
        target = sys.argv[2]
        action = sys.argv[3] if len(sys.argv) >= 4 else "toggle"
        val = "toggle"
        if action in ["1", "true", "True"]:
            val = "1"
        elif action in ["0", "false", "False"]:
            val = "0"
        run_cmd(["pactl", "set-sink-mute", target, val])
        print(json.dumps({"ok": True, "action": "sink-mute", "target": target, "value": val}))
        return

    if cmd == "source-volume" and len(sys.argv) >= 4:
        target = sys.argv[2]
        val = int(sys.argv[3])
        clamped = max(0, min(100, val))
        run_cmd(["pactl", "set-source-volume", target, f"{clamped}%"])
        print(json.dumps({"ok": True, "action": "source-volume", "target": target, "value": clamped}))
        return

    if cmd == "source-mute" and len(sys.argv) >= 3:
        target = sys.argv[2]
        action = sys.argv[3] if len(sys.argv) >= 4 else "toggle"
        val = "toggle"
        if action in ["1", "true", "True"]:
            val = "1"
        elif action in ["0", "false", "False"]:
            val = "0"
        run_cmd(["pactl", "set-source-mute", target, val])
        print(json.dumps({"ok": True, "action": "source-mute", "target": target, "value": val}))
        return

    if cmd == "app-volume" and len(sys.argv) >= 4:
        target = sys.argv[2]
        val = int(sys.argv[3])
        clamped = max(0, min(100, val))
        run_cmd(["pactl", "set-sink-input-volume", str(target), f"{clamped}%"])
        print(json.dumps({"ok": True, "action": "app-volume", "target": target, "value": clamped}))
        return

    if cmd == "app-mute" and len(sys.argv) >= 3:
        target = sys.argv[2]
        action = sys.argv[3] if len(sys.argv) >= 4 else "toggle"
        val = "toggle"
        if action in ["1", "true", "True"]:
            val = "1"
        elif action in ["0", "false", "False"]:
            val = "0"
        run_cmd(["pactl", "set-sink-input-mute", str(target), val])
        print(json.dumps({"ok": True, "action": "app-mute", "target": target, "value": val}))
        return

    print(json.dumps({"error": f"Unknown command: {cmd}"}))


if __name__ == "__main__":
    main()
