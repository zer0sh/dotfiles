import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../.." as Root
import "../settings" as Settings

// Battery Sub-Page — Material You Pixel Glassmorphism Battery Dashboard
Item {
    id: batteryPanel

    signal back()

    property var controlCenterRef: null

    // Battery metrics loaded via battery-info.py
    property int capacity: 0
    property string status: "Unknown"
    property bool acOnline: false
    property real energyNowWh: 0.0
    property real energyFullWh: 0.0
    property real energyDesignWh: 0.0
    property real powerW: 0.0
    property real voltageV: 0.0
    property int cycles: 0
    property string technology: "Li-poly"
    property string threshold: ""
    property real healthPercent: 100.0
    property int timeRemainingMin: 0
    property var connectedDevices: []
    property bool isLoaded: false
    property bool refreshing: false
    property string currentProfile: (controlCenterRef && controlCenterRef.powerProfile) ? controlCenterRef.powerProfile : "balanced"

    Connections {
        target: controlCenterRef
        function onPowerProfileChanged() {
            if (controlCenterRef && controlCenterRef.powerProfile) {
                batteryPanel.currentProfile = controlCenterRef.powerProfile;
            }
        }
    }

    Process {
        id: getProfileProc
        command: ["powerprofilesctl", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                var p = text.trim();
                if (p === "power-saver" || p === "balanced" || p === "performance") {
                    batteryPanel.currentProfile = p;
                    if (controlCenterRef) controlCenterRef.powerProfile = p;
                }
            }
        }
    }

    Process {
        id: setProfileProc
        onExited: {
            getProfileProc.running = true;
            if (controlCenterRef && typeof controlCenterRef.updateWaybar === "function") {
                controlCenterRef.updateWaybar(11);
            }
        }
    }

    function setProfile(name) {
        batteryPanel.currentProfile = name;
        if (controlCenterRef && typeof controlCenterRef.setPowerProfile === "function") {
            controlCenterRef.setPowerProfile(name);
        } else {
            setProfileProc.command = ["powerprofilesctl", "set", name];
            setProfileProc.running = true;
        }
    }

    Process {
        id: batteryProc
        command: ["/home/zero/.config/quickshell/scripts/battery-info.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var data = JSON.parse(text.trim());
                    batteryPanel.capacity = data.capacity !== undefined ? data.capacity : 0;
                    batteryPanel.status = data.status || "Unknown";
                    batteryPanel.acOnline = !!data.ac_online;
                    batteryPanel.energyNowWh = data.energy_now_wh || 0.0;
                    batteryPanel.energyFullWh = data.energy_full_wh || 0.0;
                    batteryPanel.energyDesignWh = data.energy_design_wh || 0.0;
                    batteryPanel.powerW = data.power_w || 0.0;
                    batteryPanel.voltageV = data.voltage_v || 0.0;
                    batteryPanel.cycles = data.cycles || 0;
                    batteryPanel.technology = data.technology || "Li-poly";
                    batteryPanel.threshold = data.threshold || "";
                    batteryPanel.healthPercent = data.health_percent || 100.0;
                    batteryPanel.timeRemainingMin = data.time_remaining_min || 0;
                    batteryPanel.connectedDevices = Array.isArray(data.connected_devices) ? data.connected_devices : [];
                    batteryPanel.isLoaded = true;
                } catch (e) {
                    console.log("Battery parse error:", e);
                }
                batteryPanel.refreshing = false;
            }
        }
        onExited: (code, status) => {
            batteryPanel.refreshing = false;
        }
    }

    readonly property bool isActuallyVisible: (controlCenterRef ? (controlCenterRef.panelVisible && controlCenterRef.currentPage === "battery") : visible)

    onIsActuallyVisibleChanged: {
        if (isActuallyVisible) {
            refresh();
        }
    }

    Timer {
        interval: 10000
        repeat: true
        running: batteryPanel.isActuallyVisible
        onTriggered: {
            if (!batteryProc.running) batteryProc.running = true;
        }
    }

    Component.onCompleted: {
        batteryProc.running = true;
        getProfileProc.running = true;
    }

    function refresh() {
        refreshing = true;
        if (!batteryProc.running) batteryProc.running = true;
        if (!getProfileProc.running) getProfileProc.running = true;
        Settings.LockService.refresh();
    }

    function deviceBatteryColor(pct, state) {
        if (state === "charging") return Root.Theme.connected;
        if (pct <= 20) return Root.Theme.error;
        if (pct <= 40) return Root.Theme.warning || Root.Theme.primary;
        return Root.Theme.primary;
    }

    function batteryStateColor() {
        if (status === "Charging") return Root.Theme.connected;
        if (capacity <= 20) return Root.Theme.error;
        return Root.Theme.primary;
    }

    function batteryIcon() {
        if (status === "Charging") return "battery_charging_full";
        if (capacity <= 15) return "battery_alert";
        if (capacity <= 30) return "battery_2_bar";
        if (capacity <= 50) return "battery_3_bar";
        if (capacity <= 70) return "battery_4_bar";
        if (capacity <= 85) return "battery_5_bar";
        if (capacity <= 95) return "battery_6_bar";
        return "battery_full";
    }

    function statusText() {
        if (status === "Charging") return "Charging";
        if (status === "Discharging") return "Discharging";
        if (status === "Full") return "Fully Charged";
        if (acOnline) return "Plugged in";
        return status;
    }

    function timeEstimateText() {
        if (timeRemainingMin <= 0) {
            if (status === "Full") return "Battery at 100%";
            if (acOnline) return "Calculating charge time...";
            return "Calculating battery life...";
        }
        var h = Math.floor(timeRemainingMin / 60);
        var m = timeRemainingMin % 60;
        var prefix = status === "Charging" ? "Full charge in approx. " : "About ";
        var suffix = status === "Charging" ? "" : " remaining";
        if (h > 0) {
            return prefix + h + " h " + (m > 0 ? (m + " min") : "") + suffix;
        }
        return prefix + m + " min" + suffix;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 12

        // Header: Back button + Title + Refresh
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                Layout.alignment: Qt.AlignVCenter
                radius: 20
                color: backMA.containsMouse ? Root.Theme.surfaceContainerHigh : Qt.rgba(255, 255, 255, 0.08)
                border.width: 1
                border.color: Qt.rgba(255, 255, 255, 0.12)
                Behavior on color { ColorAnimation { duration: 100 } }

                Text {
                    anchors.centerIn: parent
                    text: "arrow_back"
                    font.family: Root.Theme.iconFont
                    font.pixelSize: 22
                    color: Root.Theme.textPrimary
                }

                MouseArea {
                    id: backMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: batteryPanel.back()
                }
            }

            ColumnLayout {
                spacing: 1
                Layout.fillWidth: true
                Layout.leftMargin: 4
                Layout.alignment: Qt.AlignVCenter

                Text {
                    text: "Energy & Performance"
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                    color: Root.Theme.textPrimary
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }

                Text {
                    text: "Hardware energy, health and connected peripherals"
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: 12
                    color: Root.Theme.textSecondary
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                Layout.alignment: Qt.AlignVCenter
                radius: 20
                color: refreshMA.containsMouse ? Root.Theme.surfaceContainerHigh : Qt.rgba(255, 255, 255, 0.06)
                border.width: 1
                border.color: Qt.rgba(255, 255, 255, 0.10)
                Behavior on color { ColorAnimation { duration: 100 } }

                Text {
                    id: refreshIcon
                    anchors.centerIn: parent
                    text: "refresh"
                    font.family: Root.Theme.iconFont
                    font.pixelSize: 20
                    color: Root.Theme.textSecondary

                    RotationAnimation on rotation {
                        from: 0
                        to: 360
                        duration: 800
                        loops: Animation.Infinite
                        running: batteryPanel.refreshing
                    }
                }

                MouseArea {
                    id: refreshMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: batteryPanel.refresh()
                }
            }
        }

        // Top Row: Hero Card (Gauge + Status) + Power Profile Selector
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: 192
            spacing: 14

            // Hero Card
            Rectangle {
                Layout.fillWidth: true
                Layout.minimumWidth: 320
                Layout.preferredWidth: 460
                Layout.fillHeight: true
                radius: 24
                color: Qt.rgba(255, 255, 255, 0.08)
                border.width: 1
                border.color: Qt.rgba(255, 255, 255, 0.14)
                clip: true

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 18

                    // Circular battery badge
                    Rectangle {
                        Layout.preferredWidth: 112
                        Layout.preferredHeight: 112
                        radius: 56
                        Layout.alignment: Qt.AlignVCenter
                        color: Qt.rgba(0, 0, 0, 0.25)
                        border.width: 3
                        border.color: batteryPanel.batteryStateColor()

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 2

                            Text {
                                text: batteryPanel.batteryIcon()
                                font.family: Root.Theme.iconFont
                                font.pixelSize: 34
                                color: batteryPanel.batteryStateColor()
                                Layout.alignment: Qt.AlignHCenter
                            }

                            Text {
                                text: batteryPanel.capacity + "%"
                                font.family: Root.Theme.fontFamily
                                font.pixelSize: 23
                                font.weight: Font.Bold
                                color: Root.Theme.textPrimary
                                Layout.alignment: Qt.AlignHCenter
                            }
                        }
                    }

                    // Battery status details
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 7

                        Item { Layout.fillHeight: true }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                text: batteryPanel.statusText()
                                font.family: Root.Theme.fontFamily
                                font.pixelSize: 20
                                font.weight: Font.DemiBold
                                color: Root.Theme.textPrimary
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                visible: batteryPanel.acOnline
                                Layout.preferredHeight: 22
                                Layout.preferredWidth: 72
                                radius: 11
                                color: Qt.rgba(Root.Theme.connected.r, Root.Theme.connected.g, Root.Theme.connected.b, 0.20)

                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 3
                                    Text {
                                        text: "bolt"
                                        font.family: Root.Theme.iconFont
                                        font.pixelSize: 12
                                        color: Root.Theme.connected
                                    }
                                    Text {
                                        text: "AC ON"
                                        font.family: Root.Theme.fontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                        color: Root.Theme.connected
                                    }
                                }
                            }
                        }

                        Text {
                            text: batteryPanel.timeEstimateText()
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: Root.Theme.primary
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        // Progress bar
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 8
                            radius: 4
                            color: Qt.rgba(255, 255, 255, 0.12)

                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: Math.max(0, parent.width * (batteryPanel.capacity / 100.0))
                                radius: 4
                                color: batteryPanel.batteryStateColor()
                                Behavior on width { NumberAnimation { duration: 300 } }
                            }
                        }

                        Text {
                            text: batteryPanel.energyNowWh + " Wh of " + batteryPanel.energyFullWh + " Wh available"
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: 12
                            color: Root.Theme.textSecondary
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        Item { Layout.fillHeight: true }
                    }
                }
            }

            // Right Column: Power Profile + Screen Lock Timeout (Split in Half)
            ColumnLayout {
                Layout.fillWidth: false
                Layout.preferredWidth: 340
                Layout.minimumWidth: 340
                Layout.maximumWidth: 340
                Layout.fillHeight: true
                spacing: 10

                // Power Profile Card
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 20
                    color: Qt.rgba(255, 255, 255, 0.08)
                    border.width: 1
                    border.color: Qt.rgba(255, 255, 255, 0.14)
                    clip: true

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "speed"
                                font.family: Root.Theme.iconFont
                                font.pixelSize: 18
                                color: Root.Theme.primary
                            }

                            Text {
                                text: "Power Profile"
                                font.family: Root.Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Root.Theme.textPrimary
                            }
                        }

                        // 3-Segmented Pill Selector
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 8

                            // Power Saver
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 14
                                color: batteryPanel.currentProfile === "power-saver"
                                    ? Root.Theme.primary
                                    : (saverMA.containsMouse ? Qt.rgba(255, 255, 255, 0.12) : Qt.rgba(255, 255, 255, 0.08))
                                border.width: 1
                                border.color: batteryPanel.currentProfile === "power-saver"
                                    ? Root.Theme.primary
                                    : Qt.rgba(255, 255, 255, 0.12)
                                Behavior on color { ColorAnimation { duration: 120 } }

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 3

                                    Text {
                                        text: "energy_savings_leaf"
                                        font.family: Root.Theme.iconFont
                                        font.pixelSize: 20
                                        color: (batteryPanel.currentProfile === "power-saver")
                                            ? Root.Theme.tileActiveText
                                            : Root.Theme.textSecondary
                                        Layout.alignment: Qt.AlignHCenter
                                    }

                                    Text {
                                        text: "Saver"
                                        font.family: Root.Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        color: (batteryPanel.currentProfile === "power-saver")
                                            ? Root.Theme.tileActiveText
                                            : Root.Theme.textPrimary
                                        Layout.alignment: Qt.AlignHCenter
                                    }
                                }

                                MouseArea {
                                    id: saverMA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: batteryPanel.setProfile("power-saver")
                                }
                            }

                            // Balanced
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 14
                                color: batteryPanel.currentProfile === "balanced"
                                    ? Root.Theme.primary
                                    : (balMA.containsMouse ? Qt.rgba(255, 255, 255, 0.12) : Qt.rgba(255, 255, 255, 0.08))
                                border.width: 1
                                border.color: batteryPanel.currentProfile === "balanced"
                                    ? Root.Theme.primary
                                    : Qt.rgba(255, 255, 255, 0.12)
                                Behavior on color { ColorAnimation { duration: 120 } }

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 3

                                    Text {
                                        text: "tune"
                                        font.family: Root.Theme.iconFont
                                        font.pixelSize: 20
                                        color: (batteryPanel.currentProfile === "balanced")
                                            ? Root.Theme.tileActiveText
                                            : Root.Theme.textSecondary
                                        Layout.alignment: Qt.AlignHCenter
                                    }

                                    Text {
                                        text: "Balanced"
                                        font.family: Root.Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        color: (batteryPanel.currentProfile === "balanced")
                                            ? Root.Theme.tileActiveText
                                            : Root.Theme.textPrimary
                                        Layout.alignment: Qt.AlignHCenter
                                    }
                                }

                                MouseArea {
                                    id: balMA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: batteryPanel.setProfile("balanced")
                                }
                            }

                            // Performance
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 14
                                color: batteryPanel.currentProfile === "performance"
                                    ? Root.Theme.primary
                                    : (perfMA.containsMouse ? Qt.rgba(255, 255, 255, 0.12) : Qt.rgba(255, 255, 255, 0.08))
                                border.width: 1
                                border.color: batteryPanel.currentProfile === "performance"
                                    ? Root.Theme.primary
                                    : Qt.rgba(255, 255, 255, 0.12)
                                Behavior on color { ColorAnimation { duration: 120 } }

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 3

                                    Text {
                                        text: "speed"
                                        font.family: Root.Theme.iconFont
                                        font.pixelSize: 20
                                        color: (batteryPanel.currentProfile === "performance")
                                            ? Root.Theme.tileActiveText
                                            : Root.Theme.textSecondary
                                        Layout.alignment: Qt.AlignHCenter
                                    }

                                    Text {
                                        text: "Performance"
                                        font.family: Root.Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        color: (batteryPanel.currentProfile === "performance")
                                            ? Root.Theme.tileActiveText
                                            : Root.Theme.textPrimary
                                        Layout.alignment: Qt.AlignHCenter
                                    }
                                }

                                MouseArea {
                                    id: perfMA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: batteryPanel.setProfile("performance")
                                }
                            }
                        }
                    }
                }

                // Screen Lock Timeout Card (5m, 25m, 1h)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 20
                    color: Qt.rgba(255, 255, 255, 0.08)
                    border.width: 1
                    border.color: Qt.rgba(255, 255, 255, 0.14)
                    clip: true

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "lock"
                                font.family: Root.Theme.iconFont
                                font.pixelSize: 18
                                color: Root.Theme.primary
                            }

                            Text {
                                text: "Screen Lock"
                                font.family: Root.Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: Root.Theme.textPrimary
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                visible: Settings.LockService.enabled
                                text: Settings.LockService.formattedTime
                                font.family: Root.Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                color: Root.Theme.primary
                            }
                        }

                        // 3 Options: 5 min, 25 min, 1 hour
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 8

                            // 5 min (300s)
                            Rectangle {
                                id: lock5Pill
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 14
                                readonly property bool isActive: Settings.LockService.enabled && Settings.LockService.timeoutSeconds === 300
                                color: isActive
                                    ? Root.Theme.primary
                                    : (lock5MA.containsMouse ? Qt.rgba(255, 255, 255, 0.12) : Qt.rgba(255, 255, 255, 0.08))
                                border.width: 1
                                border.color: isActive
                                    ? Root.Theme.primary
                                    : Qt.rgba(255, 255, 255, 0.12)
                                Behavior on color { ColorAnimation { duration: 120 } }

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 3

                                    Text {
                                        text: "timer"
                                        font.family: Root.Theme.iconFont
                                        font.pixelSize: 20
                                        color: lock5Pill.isActive
                                            ? Root.Theme.tileActiveText
                                            : Root.Theme.textSecondary
                                        Layout.alignment: Qt.AlignHCenter
                                    }

                                    Text {
                                        text: "5 min"
                                        font.family: Root.Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        color: lock5Pill.isActive
                                            ? Root.Theme.tileActiveText
                                            : Root.Theme.textPrimary
                                        Layout.alignment: Qt.AlignHCenter
                                    }
                                }

                                MouseArea {
                                    id: lock5MA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Settings.LockService.setTimeout(300)
                                }
                            }

                            // 25 min (1500s)
                            Rectangle {
                                id: lock25Pill
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 14
                                readonly property bool isActive: Settings.LockService.enabled && Settings.LockService.timeoutSeconds === 1500
                                color: isActive
                                    ? Root.Theme.primary
                                    : (lock25MA.containsMouse ? Qt.rgba(255, 255, 255, 0.12) : Qt.rgba(255, 255, 255, 0.08))
                                border.width: 1
                                border.color: isActive
                                    ? Root.Theme.primary
                                    : Qt.rgba(255, 255, 255, 0.12)
                                Behavior on color { ColorAnimation { duration: 120 } }

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 3

                                    Text {
                                        text: "timer"
                                        font.family: Root.Theme.iconFont
                                        font.pixelSize: 20
                                        color: lock25Pill.isActive
                                            ? Root.Theme.tileActiveText
                                            : Root.Theme.textSecondary
                                        Layout.alignment: Qt.AlignHCenter
                                    }

                                    Text {
                                        text: "25 min"
                                        font.family: Root.Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        color: lock25Pill.isActive
                                            ? Root.Theme.tileActiveText
                                            : Root.Theme.textPrimary
                                        Layout.alignment: Qt.AlignHCenter
                                    }
                                }

                                MouseArea {
                                    id: lock25MA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Settings.LockService.setTimeout(1500)
                                }
                            }

                            // 1 hour (3600s)
                            Rectangle {
                                id: lock1hPill
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 14
                                readonly property bool isActive: Settings.LockService.enabled && Settings.LockService.timeoutSeconds === 3600
                                color: isActive
                                    ? Root.Theme.primary
                                    : (lock1hMA.containsMouse ? Qt.rgba(255, 255, 255, 0.12) : Qt.rgba(255, 255, 255, 0.08))
                                border.width: 1
                                border.color: isActive
                                    ? Root.Theme.primary
                                    : Qt.rgba(255, 255, 255, 0.12)
                                Behavior on color { ColorAnimation { duration: 120 } }

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 3

                                    Text {
                                        text: "hourglass_top"
                                        font.family: Root.Theme.iconFont
                                        font.pixelSize: 20
                                        color: lock1hPill.isActive
                                            ? Root.Theme.tileActiveText
                                            : Root.Theme.textSecondary
                                        Layout.alignment: Qt.AlignHCenter
                                    }

                                    Text {
                                        text: "1 hour"
                                        font.family: Root.Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        color: lock1hPill.isActive
                                            ? Root.Theme.tileActiveText
                                            : Root.Theme.textPrimary
                                        Layout.alignment: Qt.AlignHCenter
                                    }
                                }

                                MouseArea {
                                    id: lock1hMA
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Settings.LockService.setTimeout(3600)
                                }
                            }
                        }
                    }
                }
            }
        }

        // Hardware Metrics Grid (4 Cards: Health, Power Draw, Cycles, Protection)
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 104
            spacing: 12

            // Card 1: Battery Health
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 20
                color: Qt.rgba(255, 255, 255, 0.08)
                border.width: 1
                border.color: Qt.rgba(255, 255, 255, 0.14)
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Text {
                            text: "health_and_safety"
                            font.family: Root.Theme.iconFont
                            font.pixelSize: 18
                            color: Root.Theme.primary
                        }
                        Text {
                            text: "Battery Health"
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Root.Theme.textSecondary
                        }
                    }

                    Item { Layout.fillHeight: true }

                    Text {
                        text: batteryPanel.healthPercent + "%"
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 22
                        font.weight: Font.Bold
                        color: Root.Theme.textPrimary
                    }

                    Item { Layout.preferredHeight: 4 }

                    Text {
                        text: batteryPanel.energyFullWh + " / " + batteryPanel.energyDesignWh + " Wh"
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 11
                        color: Root.Theme.textSecondary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            // Card 2: Real-time power draw
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 20
                color: Qt.rgba(255, 255, 255, 0.08)
                border.width: 1
                border.color: Qt.rgba(255, 255, 255, 0.14)
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Text {
                            text: "bolt"
                            font.family: Root.Theme.iconFont
                            font.pixelSize: 18
                            color: Root.Theme.connected
                        }
                        Text {
                            text: "Current Draw"
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Root.Theme.textSecondary
                        }
                    }

                    Item { Layout.fillHeight: true }

                    Text {
                        text: batteryPanel.powerW + " W"
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 22
                        font.weight: Font.Bold
                        color: Root.Theme.textPrimary
                    }

                    Item { Layout.preferredHeight: 4 }

                    Text {
                        text: batteryPanel.voltageV + " V • " + (batteryPanel.status === "Charging" ? "Charging" : (batteryPanel.acOnline ? "AC" : "Discharge"))
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 11
                        color: Root.Theme.textSecondary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            // Card 3: Charge cycles and technology
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 20
                color: Qt.rgba(255, 255, 255, 0.08)
                border.width: 1
                border.color: Qt.rgba(255, 255, 255, 0.14)
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Text {
                            text: "autorenew"
                            font.family: Root.Theme.iconFont
                            font.pixelSize: 18
                            color: Root.Theme.primary
                        }
                        Text {
                            text: "Charge Cycles"
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Root.Theme.textSecondary
                        }
                    }

                    Item { Layout.fillHeight: true }

                    Text {
                        text: batteryPanel.cycles + " cycles"
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 22
                        font.weight: Font.Bold
                        color: Root.Theme.textPrimary
                    }

                    Item { Layout.preferredHeight: 4 }

                    Text {
                        text: batteryPanel.technology + " • Normal"
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 11
                        color: Root.Theme.textSecondary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            // Card 4: Conservation / Battery Protection Limit
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 20
                color: Qt.rgba(255, 255, 255, 0.08)
                border.width: 1
                border.color: Qt.rgba(255, 255, 255, 0.14)
                clip: true

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Text {
                            text: "verified_user"
                            font.family: Root.Theme.iconFont
                            font.pixelSize: 18
                            color: Root.Theme.primary
                        }
                        Text {
                            text: "Battery Protection"
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Root.Theme.textSecondary
                        }
                    }

                    Item { Layout.fillHeight: true }

                    Text {
                        text: batteryPanel.threshold !== "" ? ("Limit " + batteryPanel.threshold + "%") : "100% Standard"
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 22
                        font.weight: Font.Bold
                        color: Root.Theme.textPrimary
                    }

                    Item { Layout.preferredHeight: 4 }

                    Text {
                        text: "Conservation mode"
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 11
                        color: Root.Theme.connected
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }
        }

        // Bottom Row: Connected Devices Battery Strip (Universal UPower / Kernel HID / BlueZ)
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 138
            radius: 20
            color: Qt.rgba(255, 255, 255, 0.08)
            border.width: 1
            border.color: Qt.rgba(255, 255, 255, 0.14)
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.topMargin: 12
                anchors.bottomMargin: 12
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: "devices_other"
                        font.family: Root.Theme.iconFont
                        font.pixelSize: 17
                        color: Root.Theme.primary
                    }

                    Text {
                        text: "Connected Devices"
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Root.Theme.textPrimary
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        height: 22
                        implicitWidth: devCountText.implicitWidth + 16
                        radius: 11
                        color: batteryPanel.connectedDevices.length > 0
                            ? Qt.rgba(Root.Theme.primary.r, Root.Theme.primary.g, Root.Theme.primary.b, 0.20)
                            : Qt.rgba(255, 255, 255, 0.06)
                        border.width: 1
                        border.color: batteryPanel.connectedDevices.length > 0
                            ? Qt.rgba(Root.Theme.primary.r, Root.Theme.primary.g, Root.Theme.primary.b, 0.45)
                            : Qt.rgba(255, 255, 255, 0.10)

                        Text {
                            id: devCountText
                            anchors.centerIn: parent
                            text: batteryPanel.connectedDevices.length > 0
                                ? (batteryPanel.connectedDevices.length + " detected")
                                : "UPower • HID • BlueZ"
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            color: batteryPanel.connectedDevices.length > 0 ? Root.Theme.primary : Root.Theme.textSecondary
                        }
                    }
                }

                // Device list when peripherals report battery
                ListView {
                    visible: batteryPanel.connectedDevices.length > 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    orientation: ListView.Horizontal
                    spacing: 10
                    clip: true
                    model: batteryPanel.connectedDevices

                    delegate: Rectangle {
                        required property var modelData
                        width: 272
                        height: ListView.view.height
                        radius: 16
                        color: Qt.rgba(255, 255, 255, 0.05)
                        border.width: 1
                        border.color: Qt.rgba(255, 255, 255, 0.10)

                        readonly property color batColor: batteryPanel.deviceBatteryColor(modelData.percentage, modelData.state)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            anchors.topMargin: 12
                            anchors.bottomMargin: 12
                            spacing: 12

                            Rectangle {
                                Layout.preferredWidth: 38
                                Layout.preferredHeight: 38
                                Layout.alignment: Qt.AlignVCenter
                                radius: 19
                                color: Qt.rgba(batColor.r, batColor.g, batColor.b, 0.18)

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.icon || "devices_other"
                                    font.family: Root.Theme.iconFont
                                    font.pixelSize: 20
                                    color: batColor
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 5

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Text {
                                        text: modelData.name || "Device"
                                        font.family: Root.Theme.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        color: Root.Theme.textPrimary
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        text: modelData.percentage + "%"
                                        font.family: Root.Theme.fontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.Bold
                                        color: batColor
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 6
                                    radius: 3
                                    color: Root.Theme.sliderTrack

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        width: Math.max(0, Math.min(parent.width, parent.width * (modelData.percentage / 100.0)))
                                        radius: parent.radius
                                        color: batColor
                                    }
                                }

                                Text {
                                    text: (modelData.state === "charging" ? "Charging • " : "") + (modelData.source || "UPower")
                                    font.family: Root.Theme.fontFamily
                                    font.pixelSize: 10
                                    color: Root.Theme.textSecondary
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                        }
                    }
                }

                // Clean empty state when no external battery peripherals are currently connected
                RowLayout {
                    visible: batteryPanel.connectedDevices.length === 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 34
                        Layout.preferredHeight: 34
                        Layout.alignment: Qt.AlignVCenter
                        radius: 17
                        color: Qt.rgba(255, 255, 255, 0.06)

                        Text {
                            anchors.centerIn: parent
                            text: "bluetooth_searching"
                            font.family: Root.Theme.iconFont
                            font.pixelSize: 18
                            color: Root.Theme.textSecondary
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 1

                        Text {
                            text: "No battery-powered peripherals connected"
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: Root.Theme.textPrimary
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }

                        Text {
                            text: "Automatically monitors Bluetooth headphones, mice, keyboards, controllers and USB HID devices"
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: 11
                            color: Root.Theme.textSecondary
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
