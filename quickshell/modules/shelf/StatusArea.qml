import QtQuick
import Quickshell
import Quickshell.Io
import "../.." as Root
import "../notifications" as Notifications

// StatusArea — Shelf status icon cluster (WiFi/Bluetooth/Battery/Volume/Clock)
// WiFi: nmcli CLI polling
// Bluetooth: bluetoothctl CLI polling
// Battery: Conditional via /sys/class/power_supply/BAT0
// Volume: Native Pipewire
// Clock: Timer-driven HH:mm
Item {
    id: root

    implicitWidth: statusRow.implicitWidth
    implicitHeight: statusRow.implicitHeight
    width: implicitWidth
    height: implicitHeight

    // ── DND state ──
    readonly property bool isDnd: Notifications.NotificationService.dndEnabled

    // ── WiFi / Bluetooth / Battery state (via SystemStatusService) ──
    readonly property int wifiSignal: Root.SystemStatusService.wifiSignal
    readonly property bool btPowered: Root.SystemStatusService.btEnabled
    readonly property bool hasBattery: Root.SystemStatusService.hasBattery
    readonly property int batteryLevel: Root.SystemStatusService.batteryLevel
    readonly property bool batteryCharging: Root.SystemStatusService.batteryCharging

    // ── Volume state (via AudioService) ──
    readonly property real currentVolume: Root.AudioService.sinkVolume
    readonly property bool currentMuted: Root.AudioService.sinkMuted

    // ── Clock ──
    property string timeText: Qt.formatDateTime(new Date(), "HH:mm")

    // ── Icon helpers ──
    function wifiIcon(signal) {
        if (signal < 0)   return "󰤭"  // disconnected
        if (signal <= 25) return "󰤯"  // weak
        if (signal <= 50) return "󰤟"  // fair
        if (signal <= 75) return "󰤢"  // good
        return "󰤨"                    // excellent
    }

    function volumeIcon(level, muted) {
        if (muted || level === 0) return "󰝟"
        if (level < 0.34) return "󰕿"
        if (level < 0.67) return "󰖀"
        return "󰕾"
    }

    function batteryIcon(level, charging) {
        if (charging) return "󰂄"
        if (level <= 10) return "󰁺"
        if (level <= 20) return "󰁻"
        if (level <= 30) return "󰁼"
        if (level <= 40) return "󰁽"
        if (level <= 50) return "󰁾"
        if (level <= 60) return "󰁿"
        if (level <= 70) return "󰂀"
        if (level <= 80) return "󰂁"
        if (level <= 90) return "󰂂"
        return "󰁹"
    }

    // Control center toggle (click handler)
    Process {
        id: ccToggleProc
        command: ["qs", "ipc", "call", "controlcenter", "toggle"]
        stdout: StdioCollector { }
    }

    // ── Clock timer (every 30 seconds — close enough for HH:mm accuracy) ──
    Timer {
        interval: 30000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.timeText = Qt.formatDateTime(new Date(), "HH:mm")
    }

    // ── UI: clickable status row ──
    MouseArea {
        id: clickArea
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: ccToggleProc.startDetached()

        Row {
            id: statusRow
            spacing: 14
            anchors.centerIn: parent

            // Do Not Disturb (DND) icon
            Text {
                visible: root.isDnd
                text: "󰂛"
                font.family: Root.Theme.fontFamily
                font.pixelSize: 20
                color: Root.Theme.primary
                verticalAlignment: Text.AlignVCenter
            }

            // WiFi icon
            Text {
                text: root.wifiIcon(root.wifiSignal)
                font.family: Root.Theme.fontFamily
                font.pixelSize: 22
                color: Root.Theme.textPrimary
                verticalAlignment: Text.AlignVCenter
            }

            // Bluetooth icon
            Text {
                text: root.btPowered ? "󰂯" : "󰂲"
                font.family: Root.Theme.fontFamily
                font.pixelSize: 22
                color: Root.Theme.textPrimary
                verticalAlignment: Text.AlignVCenter
            }

            // Battery (hidden if no battery hardware)
            Text {
                visible: root.hasBattery
                text: root.batteryIcon(root.batteryLevel, root.batteryCharging)
                font.family: Root.Theme.fontFamily
                font.pixelSize: 22
                color: root.batteryLevel <= 10 && !root.batteryCharging ? Root.Theme.error : Root.Theme.textPrimary
                verticalAlignment: Text.AlignVCenter
            }

            // Volume icon
            Text {
                text: root.volumeIcon(root.currentVolume, root.currentMuted)
                font.family: Root.Theme.fontFamily
                font.pixelSize: 22
                color: Root.Theme.textPrimary
                verticalAlignment: Text.AlignVCenter
            }

            // Clock (HH:mm)
            Text {
                text: root.timeText
                font.family: Root.Theme.fontFamily
                font.pixelSize: Root.Theme.fontSizeNormal
                color: Root.Theme.textSecondary
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
}
