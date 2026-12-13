pragma Singleton
import QtQuick
import Quickshell.Io

// Centralized backlight brightness service via brightnessctl.
// Keeps BrightnessOsd, ControlCenter, and SettingsWindow synchronized without duplicate polling.
QtObject {
    id: svc

    property real brightness: 1.0
    readonly property int brightnessPercent: Math.round(brightness * 100)
    property bool available: true
    property real savedBrightness: 0.5
    readonly property bool isMuted: brightness < 0.02

    signal externalChanged(real value)

    property bool _ready: false

    property Process _readProc: Process {
        command: ["brightnessctl", "--class=backlight", "-m"]
        stdout: StdioCollector {
            onStreamFinished: {
                var parts = text.trim().split(",")
                if (parts.length >= 5) {
                    var current = parseFloat(parts[2])
                    var max = parseFloat(parts[4])
                    if (!isNaN(current) && !isNaN(max) && max > 0) {
                        var newBrightness = Math.min(1.0, Math.max(0.0, current / max))
                        svc.available = true
                        if (svc._ready) {
                            if (Math.abs(newBrightness - svc.brightness) > 0.005) {
                                svc.brightness = newBrightness
                                if (newBrightness > 0.05) svc.savedBrightness = newBrightness
                                svc.externalChanged(newBrightness)
                            }
                        } else {
                            svc.brightness = newBrightness
                            if (newBrightness > 0.05) svc.savedBrightness = newBrightness
                            svc._ready = true
                        }
                    }
                }
            }
        }
        onExited: (code, status) => {
            if (code !== 0) svc.available = false
        }
    }

    property Process _setProc: Process {}

    Component.onCompleted: refresh()

    function refresh() {
        if (!_readProc.running) {
            _readProc.running = true
        }
    }

    function setBrightness(value) {
        var clamped = Math.min(Math.max(value, 0.0), 1.0)
        brightness = clamped
        if (clamped > 0.05) savedBrightness = clamped
        _setProc.command = ["brightnessctl", "set", Math.round(clamped * 100) + "%"]
        _setProc.running = true
    }

    function toggleMute() {
        if (brightness > 0.02) {
            savedBrightness = brightness
            setBrightness(0.0)
        } else {
            var restore = (savedBrightness > 0.05) ? savedBrightness : 0.5
            setBrightness(restore)
        }
    }
}
