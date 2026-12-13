pragma Singleton
import QtQuick
import Quickshell.Io

// Centralized system status service for WiFi, Bluetooth, and Battery.
// Eliminates duplicate nmcli/bluetoothctl/sysfs polling between StatusArea and ControlCenter.
QtObject {
    id: svc

    // ── WiFi ──
    property bool wifiEnabled: true
    property string wifiStatus: ""
    property int wifiSignal: -1  // -1 = disconnected, 0-100 = signal strength

    // ── Bluetooth ──
    property bool btEnabled: true
    property int btConnectedCount: 0
    property string btDeviceName: ""

    // ── Battery ──
    property bool hasBattery: false
    property int batteryLevel: 0
    property bool batteryCharging: false

    property Process _wifiDeviceProc: Process {
        command: ["nmcli", "-t", "-f", "TYPE,STATE,CONNECTION", "device"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = text.trim().split("\n")
                var found = false
                for (var i = 0; i < lines.length; i++) {
                    var parts = lines[i].split(":")
                    if (parts.length >= 1 && parts[0] === "wifi") {
                        found = true
                        var state = parts.length >= 2 ? parts[1] : ""
                        var conn = parts.length >= 3 ? parts.slice(2).join(":") : ""
                        if (state === "connected" || state === "connecting (getting IP address)" || state.startsWith("connecting")) {
                            svc.wifiEnabled = true
                            svc.wifiStatus = conn !== "" ? conn : "Connected"
                            if (!svc._wifiSignalProc.running) svc._wifiSignalProc.running = true
                        } else if (state === "unavailable" || state === "unmanaged") {
                            svc.wifiEnabled = false
                            svc.wifiStatus = ""
                            svc.wifiSignal = -1
                        } else {
                            svc.wifiEnabled = true
                            svc.wifiStatus = ""
                            svc.wifiSignal = -1
                        }
                        break
                    }
                }
                if (!found) {
                    svc.wifiEnabled = false
                    svc.wifiStatus = ""
                    svc.wifiSignal = -1
                }
            }
        }
    }

    property Process _wifiSignalProc: Process {
        command: ["nmcli", "-t", "-f", "ACTIVE,SIGNAL", "dev", "wifi"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = text.trim().split("\n")
                var signal = -1
                for (var i = 0; i < lines.length; i++) {
                    if (lines[i].startsWith("yes:")) {
                        var parsed = parseInt(lines[i].split(":")[1])
                        if (!isNaN(parsed)) signal = parsed
                        break
                    }
                }
                svc.wifiSignal = signal
            }
        }
    }

    property Process _btShowProc: Process {
        command: ["bluetoothctl", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                svc.btEnabled = text.includes("Powered: yes")
                if (svc.btEnabled) {
                    if (!svc._btConnectedProc.running) svc._btConnectedProc.running = true
                } else {
                    svc.btConnectedCount = 0
                    svc.btDeviceName = ""
                }
            }
        }
    }

    property Process _btConnectedProc: Process {
        command: ["bluetoothctl", "devices", "Connected"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = text.trim().split("\n")
                var count = 0
                var firstName = ""
                for (var i = 0; i < lines.length; i++) {
                    var trimmed = lines[i].trim()
                    if (trimmed.startsWith("Device")) {
                        count++
                        if (firstName === "") {
                            firstName = trimmed.replace(/^Device\s+\S+\s+/, "")
                        }
                    }
                }
                svc.btConnectedCount = count
                svc.btDeviceName = firstName
            }
        }
    }

    property Process _batteryCheckProc: Process {
        command: ["sh", "-c", "test -e /sys/class/power_supply/BAT0/capacity && echo yes || echo no"]
        stdout: StdioCollector {
            onStreamFinished: {
                svc.hasBattery = text.trim() === "yes"
                if (svc.hasBattery) {
                    svc._batteryCapFile.reload()
                    svc._batteryStatusFile.reload()
                }
            }
        }
    }

    property FileView _batteryCapFile: FileView {
        path: "/sys/class/power_supply/BAT0/capacity"
        blockLoading: true
        onLoaded: {
            var val = parseInt(text().trim())
            if (!isNaN(val)) svc.batteryLevel = val
        }
    }

    property FileView _batteryStatusFile: FileView {
        path: "/sys/class/power_supply/BAT0/status"
        blockLoading: true
        onLoaded: {
            var st = text().trim()
            svc.batteryCharging = (st === "Charging" || st === "Full")
        }
    }

    property Timer _pollTimer: Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: svc.refresh()
    }

    Component.onCompleted: _batteryCheckProc.running = true

    function refresh() {
        if (!_wifiDeviceProc.running) _wifiDeviceProc.running = true
        if (!_btShowProc.running) _btShowProc.running = true
        if (hasBattery) {
            _batteryCapFile.reload()
            _batteryStatusFile.reload()
        }
    }
}
