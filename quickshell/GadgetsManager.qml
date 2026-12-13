pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: manager

    readonly property string configPath: "/home/zero/.config/quickshell/gadgets.json"

    // Central definition of all available desktop gadgets
    readonly property var availableGadgets: [
        {
            id: "deskclock",
            name: "Desk Clock",
            desc: "Floating digital clock with dynamic greetings and day progress bar",
            icon: "󰥔"
        },
        {
            id: "calendar",
            name: "Desktop Calendar",
            desc: "Interactive monthly calendar with month navigation and today highlight",
            icon: "󰸗"
        },
        {
            id: "weather",
            name: "Weather Forecast",
            desc: "Weather widget showing current conditions and 2-day forecast",
            icon: "󰖐"
        },
        {
            id: "hardwarepulse",
            name: "Hardware Pulse",
            desc: "Minimalist telemetry showing CPU, RAM, temperature, and battery",
            icon: "󰍛"
        },
        {
            id: "scratchpad",
            name: "Ambient Scratchpad",
            desc: "Permanent floating to-do and quick notes with instant persistence",
            icon: "󰄵"
        },
        {
            id: "dailyspark",
            name: "Daily Spark",
            desc: "Inspiring philosophical and tech quotes from a curated dictionary",
            icon: "󰘥"
        }
    ]

    property var stateMap: ({
        "deskclock":     { "enabled": true,  "x": 670, "y": 100 },
        "calendar":      { "enabled": false, "x": 1460, "y": 650 },
        "weather":       { "enabled": false, "x": 1480, "y": 120 },
        "hardwarepulse": { "enabled": true,  "x": 80,  "y": 120 },
        "scratchpad":    { "enabled": true,  "x": 80,  "y": 650 },
        "dailyspark":    { "enabled": true,  "x": 560, "y": 720 }
    })

    signal stateChanged()

    // ── Drag & Grid Guide State ──────────────────────────────────
    readonly property int gridStep: 40
    readonly property int snapStep: 20
    property bool isDraggingGadget: false
    property string activeDragId: ""
    property real activeDragX: 0
    property real activeDragY: 0
    property real activeDragWidth: 0
    property real activeDragHeight: 0
    property bool activeDragIsOverlay: false

    function snapToGrid(value) {
        return Math.round(value / manager.snapStep) * manager.snapStep;
    }

    function startDrag(gadgetId, x, y, w, h, isOverlay) {
        manager.activeDragId = gadgetId;
        manager.activeDragX = x;
        manager.activeDragY = y;
        manager.activeDragWidth = w;
        manager.activeDragHeight = h;
        manager.activeDragIsOverlay = !!isOverlay;
        manager.isDraggingGadget = true;
    }

    function updateDrag(x, y, w, h) {
        manager.activeDragX = x;
        manager.activeDragY = y;
        if (w !== undefined) manager.activeDragWidth = w;
        if (h !== undefined) manager.activeDragHeight = h;
    }

    function endDrag() {
        manager.isDraggingGadget = false;
        manager.activeDragId = "";
        manager.activeDragIsOverlay = false;
    }

    // ── Lectura persistente al iniciar ───────────────────────────
    property Process readProc: Process {
        id: readProc
        command: ["/bin/sh", "-c", "cat " + manager.configPath + " 2>/dev/null || true"]
        stdout: StdioCollector {
            onStreamFinished: {
                var raw = text.trim();
                if (raw !== "") {
                    try {
                        var parsed = JSON.parse(raw);
                        if (parsed && typeof parsed === "object") {
                            var updated = Object.assign({}, manager.stateMap);
                            for (var k in parsed) {
                                if (parsed.hasOwnProperty(k)) {
                                    updated[k] = Object.assign({}, updated[k] || {}, parsed[k]);
                                }
                            }
                            manager.stateMap = updated;
                            manager.stateChanged();
                        }
                    } catch (e) {
                        console.warn("[GadgetsManager] Error al parsear gadgets.json:", e);
                    }
                }
            }
        }
    }

    // ── Escritura persistente en segundo plano ───────────────────
    property Process saveProc: Process {
        id: saveProc
    }

    function saveState() {
        if (saveProc.running) saveProc.running = false;
        var jsonStr = JSON.stringify(manager.stateMap, null, 2);
        saveProc.command = [
            "/bin/sh", "-c",
            "mkdir -p ~/.config/quickshell && printf '%s\\n' '" +
            jsonStr.replace(/'/g, "'\\''") +
            "' > " + manager.configPath
        ];
        saveProc.running = true;
        manager.stateChanged();
    }

    function isEnabled(gadgetId) {
        if (manager.stateMap[gadgetId] && manager.stateMap[gadgetId].enabled !== undefined) {
            return manager.stateMap[gadgetId].enabled;
        }
        return true;
    }

    function setEnabled(gadgetId, enabled) {
        var updated = Object.assign({}, manager.stateMap);
        if (!updated[gadgetId]) {
            updated[gadgetId] = { enabled: true, x: 100, y: 100 };
        }
        updated[gadgetId].enabled = enabled;
        manager.stateMap = updated;
        saveState();
    }

    function toggle(gadgetId) {
        setEnabled(gadgetId, !isEnabled(gadgetId));
    }

    function getPosition(gadgetId, defaultX, defaultY) {
        if (manager.stateMap[gadgetId]) {
            var x = manager.stateMap[gadgetId].x !== undefined ? manager.stateMap[gadgetId].x : defaultX;
            var y = manager.stateMap[gadgetId].y !== undefined ? manager.stateMap[gadgetId].y : defaultY;
            return { x: x, y: y };
        }
        return { x: defaultX, y: defaultY };
    }

    function setPosition(gadgetId, x, y) {
        var updated = Object.assign({}, manager.stateMap);
        if (!updated[gadgetId]) {
            updated[gadgetId] = { enabled: true, x: x, y: y };
        } else {
            updated[gadgetId].x = x;
            updated[gadgetId].y = y;
        }
        manager.stateMap = updated;
        saveState();
    }

    function getColorIndex(gadgetId) {
        if (manager.stateMap[gadgetId] && manager.stateMap[gadgetId].colorIndex !== undefined) {
            return manager.stateMap[gadgetId].colorIndex;
        }
        return 0;
    }

    function setColorIndex(gadgetId, index) {
        var updated = Object.assign({}, manager.stateMap);
        if (!updated[gadgetId]) {
            updated[gadgetId] = { enabled: true, x: 100, y: 100, colorIndex: index };
        } else {
            updated[gadgetId].colorIndex = index;
        }
        manager.stateMap = updated;
        saveState();
    }

    function cycleColor(gadgetId, paletteLength) {
        var len = paletteLength && paletteLength > 0 ? paletteLength : 1;
        var next = (getColorIndex(gadgetId) + 1) % len;
        setColorIndex(gadgetId, next);
    }

    // ── IPC Handler para manipulación remota ─────────────────────
    property IpcHandler ipcHandler: IpcHandler {
        target: "gadgets"
        function toggle(id: string): void {
            if (id && id !== "") manager.toggle(id);
        }
        function show(id: string): void {
            if (id && id !== "") manager.setEnabled(id, true);
        }
        function hide(id: string): void {
            if (id && id !== "") manager.setEnabled(id, false);
        }
    }

    Component.onCompleted: {
        readProc.running = true;
    }
}
