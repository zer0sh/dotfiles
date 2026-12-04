import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../.." as Root

Item {
    id: audioPanel

    signal back()

    property string currentTab: "outputs"
    property var sinks: []
    property var sources: []
    property var apps: []
    property var devices: currentTab === "inputs" ? sources : (currentTab === "apps" ? apps : sinks)
    property string defaultSinkName: ""
    property string defaultSourceName: ""
    property bool loading: false
    property bool restoringDefault: false

    // Track PipeWire native default sink and source for instant event updates without polling
    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]
    }

    Connections {
        target: Pipewire
        function onDefaultAudioSinkChanged() {
            if (audioPanel.x === 0) audioPanel.refresh();
        }
        function onDefaultAudioSourceChanged() {
            if (audioPanel.x === 0) audioPanel.refresh();
        }
    }

    // 1. Immediately hydrate from cache
    Process {
        id: readCacheProc
        command: ["cat", "/home/zero/.cache/quickshell/audio_status.json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    if (text.trim() === "") return;
                    var d = JSON.parse(text.trim());
                    audioPanel.applyState(d);
                } catch (e) {}
            }
        }
    }

    // 2. Query audio backend telemetry
    Process {
        id: fetchStatusProc
        command: ["/home/zero/dotfiles/quickshell/scripts/audio-manager.py", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                audioPanel.loading = false;
                try {
                    if (text.trim() === "") return;
                    var d = JSON.parse(text.trim());
                    audioPanel.applyState(d);
                } catch (e) {}
            }
        }
        onExited: (code, status) => {
            audioPanel.loading = false;
        }
    }

    // 3. Execution process for audio actions
    Process {
        id: actionProc
        stdout: StdioCollector {}
        onExited: (code, status) => {
            audioPanel.refresh();
        }
    }

    // 4. Restore OS default sink/source via WirePlumber + priority safeguards
    Process {
        id: restoreProc
        command: ["/home/zero/dotfiles/quickshell/scripts/audio-manager.py", "restore-default"]
        stdout: StdioCollector {
            onStreamFinished: {
                audioPanel.restoringDefault = false;
                try {
                    if (text.trim() === "") return;
                    var res = JSON.parse(text.trim());
                    if (res && res.state) {
                        audioPanel.applyState(res.state);
                    }
                } catch (e) {}
            }
        }
        onExited: (code, status) => {
            audioPanel.restoringDefault = false;
            audioPanel.refresh();
        }
    }

    // React entirely on-demand: when navigating into Audio sub-page
    onXChanged: {
        if (x === 0) {
            readCacheProc.running = true;
            refresh();
        }
    }

    function applyState(d) {
        if (!d) return;
        if (d.defaultSink !== undefined) audioPanel.defaultSinkName = d.defaultSink;
        if (d.defaultSource !== undefined) audioPanel.defaultSourceName = d.defaultSource;
        if (d.sinks !== undefined) audioPanel.sinks = d.sinks;
        if (d.sources !== undefined) audioPanel.sources = d.sources;
        if (d.apps !== undefined) audioPanel.apps = d.apps;
    }

    function refresh() {
        loading = true;
        fetchStatusProc.running = true;
    }

    function restoreDefault() {
        if (restoringDefault) return;
        restoringDefault = true;
        loading = true;
        restoreProc.running = true;
    }

    function setDefaultSink(name) {
        defaultSinkName = name;
        var list = sinks;
        for (var i = 0; i < list.length; i++) {
            list[i].isDefault = (list[i].name === name);
        }
        sinks = list;
        actionProc.command = ["/home/zero/dotfiles/quickshell/scripts/audio-manager.py", "set-sink", name];
        actionProc.running = true;
    }

    function setDefaultSource(name) {
        defaultSourceName = name;
        var list = sources;
        for (var i = 0; i < list.length; i++) {
            list[i].isDefault = (list[i].name === name);
        }
        sources = list;
        actionProc.command = ["/home/zero/dotfiles/quickshell/scripts/audio-manager.py", "set-source", name];
        actionProc.running = true;
    }

    function setSinkVolume(name, val) {
        var clamped = Math.max(0, Math.min(100, Math.round(val)));
        var list = sinks;
        for (var i = 0; i < list.length; i++) {
            if (list[i].name === name) list[i].volume = clamped;
        }
        sinks = list;
        actionProc.command = ["/home/zero/dotfiles/quickshell/scripts/audio-manager.py", "sink-volume", name, clamped.toString()];
        actionProc.running = true;
    }

    function toggleSinkMute(name) {
        var list = sinks;
        for (var i = 0; i < list.length; i++) {
            if (list[i].name === name) list[i].muted = !list[i].muted;
        }
        sinks = list;
        actionProc.command = ["/home/zero/dotfiles/quickshell/scripts/audio-manager.py", "sink-mute", name, "toggle"];
        actionProc.running = true;
    }

    function setSourceVolume(name, val) {
        var clamped = Math.max(0, Math.min(100, Math.round(val)));
        var list = sources;
        for (var i = 0; i < list.length; i++) {
            if (list[i].name === name) list[i].volume = clamped;
        }
        sources = list;
        actionProc.command = ["/home/zero/dotfiles/quickshell/scripts/audio-manager.py", "source-volume", name, clamped.toString()];
        actionProc.running = true;
    }

    function toggleSourceMute(name) {
        var list = sources;
        for (var i = 0; i < list.length; i++) {
            if (list[i].name === name) list[i].muted = !list[i].muted;
        }
        sources = list;
        actionProc.command = ["/home/zero/dotfiles/quickshell/scripts/audio-manager.py", "source-mute", name, "toggle"];
        actionProc.running = true;
    }

    function setAppVolume(id, val) {
        var clamped = Math.max(0, Math.min(100, Math.round(val)));
        var list = apps;
        for (var i = 0; i < list.length; i++) {
            if (list[i].id === id) list[i].volume = clamped;
        }
        apps = list;
        actionProc.command = ["/home/zero/dotfiles/quickshell/scripts/audio-manager.py", "app-volume", id.toString(), clamped.toString()];
        actionProc.running = true;
    }

    function toggleAppMute(id) {
        var list = apps;
        for (var i = 0; i < list.length; i++) {
            if (list[i].id === id) list[i].muted = !list[i].muted;
        }
        apps = list;
        actionProc.command = ["/home/zero/dotfiles/quickshell/scripts/audio-manager.py", "app-mute", id.toString(), "toggle"];
        actionProc.running = true;
    }

    Component.onCompleted: {
        readCacheProc.running = true;
        refresh();
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 16

        // ── Top Header Row (flat, matching Control Center & Radar pages) ──
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            // Back button
            Rectangle {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                Layout.alignment: Qt.AlignVCenter
                radius: 20
                color: backBtn.containsMouse ? Root.Theme.surfaceContainerHigh : Qt.rgba(255, 255, 255, 0.08)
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
                    id: backBtn
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: audioPanel.back()
                }
            }

            // Title & Context Status
            ColumnLayout {
                spacing: 1
                Layout.fillWidth: true
                Layout.leftMargin: 4
                Layout.alignment: Qt.AlignVCenter

                Text {
                    text: "Audio"
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                    color: Root.Theme.textPrimary
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }

                Text {
                    text: {
                        if (audioPanel.currentTab === "outputs") {
                            for (var i = 0; i < audioPanel.sinks.length; i++) {
                                if (audioPanel.sinks[i].isDefault) return audioPanel.sinks[i].label;
                            }
                            return "Audio Outputs";
                        } else if (audioPanel.currentTab === "inputs") {
                            for (var j = 0; j < audioPanel.sources.length; j++) {
                                if (audioPanel.sources[j].isDefault) return audioPanel.sources[j].label;
                            }
                            return "Audio Inputs";
                        } else {
                            return audioPanel.apps.length + " active app(s)";
                        }
                    }
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: 13
                    color: Root.Theme.textSecondary
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            // Restore OS Default button
            Rectangle {
                Layout.preferredHeight: 40
                Layout.preferredWidth: resetDefaultRow.implicitWidth + 24
                Layout.alignment: Qt.AlignVCenter
                radius: 20
                color: audioPanel.restoringDefault
                    ? Qt.rgba(Root.Theme.primary.r, Root.Theme.primary.g, Root.Theme.primary.b, 0.22)
                    : (resetDefaultMa.containsMouse ? Root.Theme.surfaceContainerHigh : Qt.rgba(255, 255, 255, 0.06))
                border.width: 1
                border.color: audioPanel.restoringDefault
                    ? Root.Theme.primary
                    : (resetDefaultMa.containsMouse ? Qt.rgba(Root.Theme.primary.r, Root.Theme.primary.g, Root.Theme.primary.b, 0.45) : Qt.rgba(255, 255, 255, 0.10))
                Behavior on color { ColorAnimation { duration: 100 } }
                Behavior on border.color { ColorAnimation { duration: 100 } }

                RowLayout {
                    id: resetDefaultRow
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: "restart_alt"
                        font.family: Root.Theme.iconFont
                        font.pixelSize: 18
                        color: resetDefaultMa.containsMouse || audioPanel.restoringDefault ? Root.Theme.primary : Root.Theme.textSecondary
                    }

                    Text {
                        text: "Reset Default"
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: Root.Theme.fontSizeXS
                        font.weight: Font.Medium
                        color: resetDefaultMa.containsMouse || audioPanel.restoringDefault ? Root.Theme.textPrimary : Root.Theme.textSecondary
                    }
                }

                MouseArea {
                    id: resetDefaultMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: audioPanel.restoreDefault()
                }
            }

            // Refresh button
            Rectangle {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                Layout.alignment: Qt.AlignVCenter
                radius: 20
                color: refreshMa.containsMouse ? Root.Theme.surfaceContainerHigh : Qt.rgba(255, 255, 255, 0.06)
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
                }

                RotationAnimation {
                    target: refreshIcon
                    property: "rotation"
                    from: 0
                    to: 360
                    duration: 800
                    loops: Animation.Infinite
                    running: audioPanel.loading
                }

                MouseArea {
                    id: refreshMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: audioPanel.refresh()
                }
            }
        }

        // ── Tabs Bar (Outputs, Inputs, Apps) ─────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // Tab Outputs
            Rectangle {
                Layout.fillWidth: true
                height: 38
                radius: 19
                color: audioPanel.currentTab === "outputs"
                    ? Qt.rgba(Root.Theme.primary.r, Root.Theme.primary.g, Root.Theme.primary.b, 0.18)
                    : (outTabMa.containsMouse ? Root.Theme.surfaceContainerHigh : Qt.rgba(255, 255, 255, 0.04))
                border.width: 1
                border.color: audioPanel.currentTab === "outputs"
                    ? Qt.rgba(Root.Theme.primary.r, Root.Theme.primary.g, Root.Theme.primary.b, 0.55)
                    : Qt.rgba(255, 255, 255, 0.08)
                Behavior on color { ColorAnimation { duration: 120 } }
                Behavior on border.color { ColorAnimation { duration: 120 } }

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: "speaker"
                        font.family: Root.Theme.iconFont
                        font.pixelSize: 16
                        color: audioPanel.currentTab === "outputs" ? Root.Theme.primary : Root.Theme.textSecondary
                    }

                    Text {
                        text: "Outputs"
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: Root.Theme.fontSizeSmall
                        font.weight: audioPanel.currentTab === "outputs" ? Font.DemiBold : Font.Normal
                        color: audioPanel.currentTab === "outputs" ? Root.Theme.textPrimary : Root.Theme.textSecondary
                    }
                }

                MouseArea {
                    id: outTabMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: audioPanel.currentTab = "outputs"
                }
            }

            // Tab Inputs
            Rectangle {
                Layout.fillWidth: true
                height: 38
                radius: 19
                color: audioPanel.currentTab === "inputs"
                    ? Qt.rgba(Root.Theme.primary.r, Root.Theme.primary.g, Root.Theme.primary.b, 0.18)
                    : (inTabMa.containsMouse ? Root.Theme.surfaceContainerHigh : Qt.rgba(255, 255, 255, 0.04))
                border.width: 1
                border.color: audioPanel.currentTab === "inputs"
                    ? Qt.rgba(Root.Theme.primary.r, Root.Theme.primary.g, Root.Theme.primary.b, 0.55)
                    : Qt.rgba(255, 255, 255, 0.08)
                Behavior on color { ColorAnimation { duration: 120 } }
                Behavior on border.color { ColorAnimation { duration: 120 } }

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: "mic"
                        font.family: Root.Theme.iconFont
                        font.pixelSize: 16
                        color: audioPanel.currentTab === "inputs" ? Root.Theme.primary : Root.Theme.textSecondary
                    }

                    Text {
                        text: "Inputs"
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: Root.Theme.fontSizeSmall
                        font.weight: audioPanel.currentTab === "inputs" ? Font.DemiBold : Font.Normal
                        color: audioPanel.currentTab === "inputs" ? Root.Theme.textPrimary : Root.Theme.textSecondary
                    }
                }

                MouseArea {
                    id: inTabMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: audioPanel.currentTab = "inputs"
                }
            }

            // Tab Apps
            Rectangle {
                Layout.fillWidth: true
                height: 38
                radius: 19
                color: audioPanel.currentTab === "apps"
                    ? Qt.rgba(Root.Theme.primary.r, Root.Theme.primary.g, Root.Theme.primary.b, 0.18)
                    : (appsTabMa.containsMouse ? Root.Theme.surfaceContainerHigh : Qt.rgba(255, 255, 255, 0.04))
                border.width: 1
                border.color: audioPanel.currentTab === "apps"
                    ? Qt.rgba(Root.Theme.primary.r, Root.Theme.primary.g, Root.Theme.primary.b, 0.55)
                    : Qt.rgba(255, 255, 255, 0.08)
                Behavior on color { ColorAnimation { duration: 120 } }
                Behavior on border.color { ColorAnimation { duration: 120 } }

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: "music_note"
                        font.family: Root.Theme.iconFont
                        font.pixelSize: 16
                        color: audioPanel.currentTab === "apps" ? Root.Theme.primary : Root.Theme.textSecondary
                    }

                    Text {
                        text: "Apps" + (audioPanel.apps.length > 0 ? " (" + audioPanel.apps.length + ")" : "")
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: Root.Theme.fontSizeSmall
                        font.weight: audioPanel.currentTab === "apps" ? Font.DemiBold : Font.Normal
                        color: audioPanel.currentTab === "apps" ? Root.Theme.textPrimary : Root.Theme.textSecondary
                    }
                }

                MouseArea {
                    id: appsTabMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: audioPanel.currentTab = "apps"
                }
            }
        }

        // ── Device List (Outputs & Inputs) ──────────────────────────
        ListView {
            id: deviceListView
            visible: audioPanel.currentTab !== "apps"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 10
            model: audioPanel.currentTab === "inputs" ? audioPanel.sources : audioPanel.sinks

            delegate: Rectangle {
                id: deviceCard
                width: ListView.view.width
                height: 98
                radius: 20
                color: modelData.isDefault
                    ? Qt.rgba(Root.Theme.primary.r, Root.Theme.primary.g, Root.Theme.primary.b, 0.12)
                    : (cardMa.containsMouse ? Root.Theme.surfaceContainerHigh : Qt.rgba(255, 255, 255, 0.04))
                border.width: modelData.isDefault ? 1.5 : 1
                border.color: modelData.isDefault
                    ? Qt.rgba(Root.Theme.primary.r, Root.Theme.primary.g, Root.Theme.primary.b, 0.65)
                    : Qt.rgba(255, 255, 255, 0.08)
                Behavior on color { ColorAnimation { duration: 120 } }

                property int currentVolume: modelData.volume
                property bool isDragging: false

                onCurrentVolumeChanged: {
                    if (!isDragging) {
                        displayVolume = modelData.volume;
                    }
                }

                property int displayVolume: modelData.volume

                Process {
                    id: devVolProc
                }

                Timer {
                    id: devVolThrottler
                    interval: 40
                    repeat: false
                    onTriggered: {
                        if (audioPanel.currentTab === "inputs") {
                            devVolProc.command = ["pactl", "set-source-volume", modelData.name, deviceCard.displayVolume + "%"];
                        } else {
                            devVolProc.command = ["pactl", "set-sink-volume", modelData.name, deviceCard.displayVolume + "%"];
                        }
                        devVolProc.running = true;
                    }
                }

                // Declared before ColumnLayout so child mute button keeps click priority
                MouseArea {
                    id: cardMa
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.rightMargin: 48
                    height: 52
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!modelData.isDefault) {
                            if (audioPanel.currentTab === "inputs") {
                                audioPanel.setDefaultSource(modelData.name);
                            } else {
                                audioPanel.setDefaultSink(modelData.name);
                            }
                        }
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    // Top Row: Icon, Titles, Default Badge, Mute Button
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        // Device Type Icon
                        Rectangle {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            Layout.alignment: Qt.AlignVCenter
                            radius: 18
                            color: modelData.isDefault ? Root.Theme.primary : Root.Theme.surfaceContainerHigh

                            Text {
                                anchors.centerIn: parent
                                text: modelData.icon || (audioPanel.currentTab === "inputs" ? "mic" : "speaker")
                                font.family: Root.Theme.iconFont
                                font.pixelSize: 18
                                color: modelData.isDefault ? Root.Theme.tileActiveText : Root.Theme.textPrimary
                            }
                        }

                        // Labels (Click to set as default)
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 1

                            Text {
                                text: modelData.label || modelData.name
                                font.family: Root.Theme.fontFamily
                                font.pixelSize: Root.Theme.fontSizeNormal
                                font.weight: modelData.isDefault ? Font.DemiBold : Font.Normal
                                color: Root.Theme.textPrimary
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Text {
                                text: modelData.nick || modelData.description || ""
                                font.family: Root.Theme.fontFamily
                                font.pixelSize: Root.Theme.fontSizeXS
                                color: Root.Theme.textSecondary
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        // Default Status Indicator
                        Rectangle {
                            visible: modelData.isDefault
                            height: 26
                            implicitWidth: defaultLabelRow.width + 16
                            Layout.alignment: Qt.AlignVCenter
                            radius: 13
                            color: Qt.rgba(Root.Theme.primary.r, Root.Theme.primary.g, Root.Theme.primary.b, 0.20)
                            border.width: 1
                            border.color: Qt.rgba(Root.Theme.primary.r, Root.Theme.primary.g, Root.Theme.primary.b, 0.45)

                            RowLayout {
                                id: defaultLabelRow
                                anchors.centerIn: parent
                                spacing: 4

                                Text {
                                    text: "check_circle"
                                    font.family: Root.Theme.iconFont
                                    font.pixelSize: 13
                                    color: Root.Theme.primary
                                }

                                Text {
                                    text: "Active"
                                    font.family: Root.Theme.fontFamily
                                    font.pixelSize: Root.Theme.fontSizeXS
                                    font.weight: Font.DemiBold
                                    color: Root.Theme.primary
                                }
                            }
                        }

                        // Mute button
                        Rectangle {
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            Layout.alignment: Qt.AlignVCenter
                            radius: 17
                            color: modelData.muted
                                ? Qt.rgba(Root.Theme.error.r, Root.Theme.error.g, Root.Theme.error.b, 0.25)
                                : (muteMa.containsMouse ? Root.Theme.surfaceContainerHigh : "transparent")
                            border.width: modelData.muted || muteMa.containsMouse ? 1 : 0
                            border.color: modelData.muted ? Qt.rgba(Root.Theme.error.r, Root.Theme.error.g, Root.Theme.error.b, 0.45) : Qt.rgba(255, 255, 255, 0.10)
                            Behavior on color { ColorAnimation { duration: 100 } }

                            Text {
                                anchors.centerIn: parent
                                text: {
                                    if (audioPanel.currentTab === "inputs") {
                                        return modelData.muted ? "mic_off" : "mic";
                                    }
                                    return modelData.muted ? "volume_off" : "volume_up";
                                }
                                font.family: Root.Theme.iconFont
                                font.pixelSize: 18
                                color: modelData.muted ? Root.Theme.error : Root.Theme.textPrimary
                            }

                            MouseArea {
                                id: muteMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (audioPanel.currentTab === "inputs") {
                                        audioPanel.toggleSourceMute(modelData.name);
                                    } else {
                                        audioPanel.toggleSinkMute(modelData.name);
                                    }
                                }
                            }
                        }
                    }

                    // Bottom Row: Volume Slider with comfortable hit area and knob
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Item {
                            id: sliderContainer
                            Layout.fillWidth: true
                            height: 28

                            // Visual Track
                            Rectangle {
                                id: trackRect
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                height: 6
                                radius: 3
                                color: Root.Theme.sliderTrack

                                Rectangle {
                                    id: fillRect
                                    height: parent.height
                                    width: Math.max(0, Math.min(trackRect.width, trackRect.width * (deviceCard.displayVolume / 100.0)))
                                    radius: parent.radius
                                    color: modelData.muted ? Root.Theme.textSecondary : Root.Theme.primary
                                }

                                // Visible thumb knob
                                Rectangle {
                                    width: 16
                                    height: 16
                                    radius: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: Math.max(0, Math.min(trackRect.width - width, trackRect.width * (deviceCard.displayVolume / 100.0) - width / 2))
                                    color: modelData.muted ? Root.Theme.textSecondary : Root.Theme.primary
                                    border.width: 2
                                    border.color: Root.Theme.panelBg
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                preventStealing: true

                                function applyVol(mx) {
                                    var pct = Math.max(0, Math.min(100, Math.round((mx / width) * 100)));
                                    deviceCard.displayVolume = pct;
                                    if (modelData.isDefault && audioPanel.currentTab === "outputs" && Pipewire.defaultAudioSink && Pipewire.defaultAudioSink.audio) {
                                        Pipewire.defaultAudioSink.audio.volume = pct / 100.0;
                                    }
                                    if (!devVolThrottler.running) {
                                        devVolThrottler.start();
                                    }
                                }

                                onPressed: (mouse) => {
                                    deviceCard.isDragging = true;
                                    applyVol(mouse.x);
                                }
                                onPositionChanged: (mouse) => {
                                    if (pressed) applyVol(mouse.x);
                                }
                                onReleased: (mouse) => {
                                    deviceCard.isDragging = false;
                                    applyVol(mouse.x);
                                    if (audioPanel.currentTab === "inputs") {
                                        devVolProc.command = ["pactl", "set-source-volume", modelData.name, deviceCard.displayVolume + "%"];
                                    } else {
                                        devVolProc.command = ["pactl", "set-sink-volume", modelData.name, deviceCard.displayVolume + "%"];
                                    }
                                    devVolProc.running = true;
                                }
                            }
                        }

                        // Percentage Label
                        Text {
                            text: deviceCard.displayVolume + "%"
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: Root.Theme.fontSizeSmall
                            font.weight: Font.Medium
                            color: modelData.muted ? Root.Theme.textSecondary : Root.Theme.textPrimary
                            Layout.preferredWidth: 40
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                }
            }
        }

        // Empty state for devices
        Text {
            visible: audioPanel.currentTab !== "apps" && deviceListView.count === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
            text: audioPanel.currentTab === "inputs" ? "No audio input devices found" : "No audio output devices found"
            font.family: Root.Theme.fontFamily
            font.pixelSize: Root.Theme.fontSizeNormal
            color: Root.Theme.textSecondary
        }

        // ── Apps List (Streams) ─────────────────────────────────────
        ListView {
            id: appListView
            visible: audioPanel.currentTab === "apps"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 10
            model: audioPanel.apps

            delegate: Rectangle {
                id: appCard
                width: ListView.view.width
                height: 98
                radius: 20
                color: appMa.containsMouse ? Root.Theme.surfaceContainerHigh : Qt.rgba(255, 255, 255, 0.04)
                border.width: 1
                border.color: Qt.rgba(255, 255, 255, 0.08)
                Behavior on color { ColorAnimation { duration: 120 } }

                property int currentVolume: modelData.volume
                property bool isDragging: false

                onCurrentVolumeChanged: {
                    if (!isDragging) {
                        appDisplayVolume = modelData.volume;
                    }
                }

                property int appDisplayVolume: modelData.volume

                Process {
                    id: appVolProc
                }

                Timer {
                    id: appVolThrottler
                    interval: 40
                    repeat: false
                    onTriggered: {
                        appVolProc.command = ["pactl", "set-sink-input-volume", modelData.id.toString(), appCard.appDisplayVolume + "%"];
                        appVolProc.running = true;
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    // Top Row: App Icon, Names, Mute Button
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        // App Icon Badge
                        Rectangle {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            Layout.alignment: Qt.AlignVCenter
                            radius: 18
                            color: Root.Theme.surfaceContainerHigh

                            Text {
                                anchors.centerIn: parent
                                text: modelData.icon || "volume_up"
                                font.family: Root.Theme.iconFont
                                font.pixelSize: 18
                                color: Root.Theme.primary
                            }
                        }

                        // App & Stream Labels
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                text: modelData.name || "Application"
                                font.family: Root.Theme.fontFamily
                                font.pixelSize: Root.Theme.fontSizeNormal
                                font.weight: Font.DemiBold
                                color: Root.Theme.textPrimary
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Text {
                                text: modelData.title || modelData.binary || "Audio stream"
                                font.family: Root.Theme.fontFamily
                                font.pixelSize: Root.Theme.fontSizeXS
                                color: Root.Theme.textSecondary
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        // App Mute button
                        Rectangle {
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            Layout.alignment: Qt.AlignVCenter
                            radius: 17
                            color: modelData.muted
                                ? Qt.rgba(Root.Theme.error.r, Root.Theme.error.g, Root.Theme.error.b, 0.25)
                                : (appMuteMa.containsMouse ? Root.Theme.surfaceContainerHigh : "transparent")
                            border.width: modelData.muted || appMuteMa.containsMouse ? 1 : 0
                            border.color: modelData.muted ? Qt.rgba(Root.Theme.error.r, Root.Theme.error.g, Root.Theme.error.b, 0.45) : Qt.rgba(255, 255, 255, 0.10)
                            Behavior on color { ColorAnimation { duration: 100 } }

                            Text {
                                anchors.centerIn: parent
                                text: modelData.muted ? "volume_off" : "volume_up"
                                font.family: Root.Theme.iconFont
                                font.pixelSize: 18
                                color: modelData.muted ? Root.Theme.error : Root.Theme.textPrimary
                            }

                            MouseArea {
                                id: appMuteMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: audioPanel.toggleAppMute(modelData.id)
                            }
                        }
                    }

                    // Bottom Row: App Volume Slider with comfortable hit area and knob
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Item {
                            id: appSliderContainer
                            Layout.fillWidth: true
                            height: 28

                            Rectangle {
                                id: appTrackRect
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                height: 6
                                radius: 3
                                color: Root.Theme.sliderTrack

                                Rectangle {
                                    id: appFillRect
                                    height: parent.height
                                    width: Math.max(0, Math.min(appTrackRect.width, appTrackRect.width * (appCard.appDisplayVolume / 100.0)))
                                    radius: parent.radius
                                    color: modelData.muted ? Root.Theme.textSecondary : Root.Theme.primary
                                }

                                // Visible thumb knob
                                Rectangle {
                                    width: 16
                                    height: 16
                                    radius: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: Math.max(0, Math.min(appTrackRect.width - width, appTrackRect.width * (appCard.appDisplayVolume / 100.0) - width / 2))
                                    color: modelData.muted ? Root.Theme.textSecondary : Root.Theme.primary
                                    border.width: 2
                                    border.color: Root.Theme.panelBg
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                preventStealing: true

                                function applyAppVol(mx) {
                                    var pct = Math.max(0, Math.min(100, Math.round((mx / width) * 100)));
                                    appCard.appDisplayVolume = pct;
                                    if (!appVolThrottler.running) {
                                        appVolThrottler.start();
                                    }
                                }

                                onPressed: (mouse) => {
                                    appCard.isDragging = true;
                                    applyAppVol(mouse.x);
                                }
                                onPositionChanged: (mouse) => {
                                    if (pressed) applyAppVol(mouse.x);
                                }
                                onReleased: (mouse) => {
                                    appCard.isDragging = false;
                                    applyAppVol(mouse.x);
                                    appVolProc.command = ["pactl", "set-sink-input-volume", modelData.id.toString(), appCard.appDisplayVolume + "%"];
                                    appVolProc.running = true;
                                }
                            }
                        }

                        Text {
                            text: appCard.appDisplayVolume + "%"
                            font.family: Root.Theme.fontFamily
                            font.pixelSize: Root.Theme.fontSizeSmall
                            font.weight: Font.Medium
                            color: modelData.muted ? Root.Theme.textSecondary : Root.Theme.textPrimary
                            Layout.preferredWidth: 40
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                }

                MouseArea {
                    id: appMa
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                }
            }
        }

        // Empty state for apps
        ColumnLayout {
            visible: audioPanel.currentTab === "apps" && appListView.count === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.alignment: Qt.AlignCenter
            spacing: 8

            Text {
                text: "music_off"
                font.family: Root.Theme.iconFont
                font.pixelSize: 32
                color: Root.Theme.textSecondary
                Layout.alignment: Qt.AlignHCenter
            }

            Text {
                text: "No applications playing audio"
                font.family: Root.Theme.fontFamily
                font.pixelSize: Root.Theme.fontSizeNormal
                color: Root.Theme.textSecondary
                Layout.alignment: Qt.AlignHCenter
            }
        }
    }
}
