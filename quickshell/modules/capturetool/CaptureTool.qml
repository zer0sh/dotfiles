import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../.." as Root

// CaptureTool — Floating, draggable, always-on-top quick capture widget
// Screenshots, area/screen recording and OCR using the existing hypr scripts.
Scope {
    id: captureTool

    readonly property string gadgetId: "capturetool"

    property bool panelVisible: Root.GadgetsManager.isEnabled(gadgetId)
    property int posX: Root.GadgetsManager.getPosition(gadgetId, 1500, 430).x
    property int posY: Root.GadgetsManager.getPosition(gadgetId, 1500, 430).y

    property bool tempHidden: false
    property bool recording: false
    property int startedAt: 0
    property int elapsedSeconds: 0
    property var pendingCommand: []

    // Include desktop audio (default sink monitor) in recordings
    property bool captureAudio: Root.GadgetsManager.getOption(gadgetId, "captureAudio", false)

    readonly property bool windowVisible: panelVisible && !tempHidden

    function formatTime(totalSeconds) {
        var minutes = Math.floor(totalSeconds / 60)
        var seconds = totalSeconds % 60
        return (minutes < 10 ? "0" : "") + minutes + ":" +
               (seconds < 10 ? "0" : "") + seconds
    }

    function toggleAudio() {
        captureAudio = !captureAudio
        Root.GadgetsManager.setOption(gadgetId, "captureAudio", captureAudio)
    }

    function refreshStatus() {
        if (!statusProc.running)
            statusProc.running = true
    }

    function runPending() {
        if (pendingCommand.length > 0) {
            actionProc.command = pendingCommand
            actionProc.running = true
            pendingCommand = []
        }
    }

    function takeShot(mode) {
        tempHidden = true
        pendingCommand = ["sh", "-c",
            "$HOME/.config/hypr/scripts/screenshot" + (mode === "area" ? " area" : "") +
            " < /dev/null"]
        actionTimer.restart()
    }

    function runOcr() {
        tempHidden = true
        pendingCommand = ["sh", "-c", "$HOME/.config/hypr/scripts/ocr < /dev/null"]
        actionTimer.restart()
    }

    function toggleRecord(mode) {
        if (recording) {
            recordProc.command = ["sh", "-c", "$HOME/.config/hypr/scripts/record < /dev/null"]
        } else {
            recordProc.command = ["sh", "-c",
                "$HOME/.config/hypr/scripts/record" + (mode === "region" ? " region" : "") +
                (captureAudio ? " audio" : "") + " < /dev/null"]
        }
        recordProc.running = true
    }

    function stopRecording() {
        if (!recording) return
        recordProc.command = ["sh", "-c", "$HOME/.config/hypr/scripts/record < /dev/null"]
        recordProc.running = true
    }

    Connections {
        target: Root.GadgetsManager
        function onStateChanged() {
            captureTool.panelVisible = Root.GadgetsManager.isEnabled(captureTool.gadgetId)
            var pos = Root.GadgetsManager.getPosition(captureTool.gadgetId, 1500, 430)
            captureTool.posX = pos.x
            captureTool.posY = pos.y
            captureTool.captureAudio = Root.GadgetsManager.getOption(captureTool.gadgetId, "captureAudio", false)
        }
    }

    IpcHandler {
        target: "capturetool"

        function toggle(): void { Root.GadgetsManager.toggle(captureTool.gadgetId) }
        function open(): void { Root.GadgetsManager.setEnabled(captureTool.gadgetId, true) }
        function close(): void { Root.GadgetsManager.setEnabled(captureTool.gadgetId, false) }
        function area(): void { captureTool.toggleRecord("region") }
        function full(): void { captureTool.toggleRecord("full") }
        function stop(): void { captureTool.stopRecording() }
        function audio(): void { captureTool.toggleAudio() }
        function audioOn(): void { if (!captureTool.captureAudio) captureTool.toggleAudio() }
        function audioOff(): void { if (captureTool.captureAudio) captureTool.toggleAudio() }
        function ocr(): void { captureTool.runOcr() }
        function shotArea(): void { captureTool.takeShot("area") }
        function shotFull(): void { captureTool.takeShot("full") }
    }

    Timer {
        id: actionTimer
        interval: 350
        repeat: false
        onTriggered: captureTool.runPending()
    }

    // Safety net: never leave the widget hidden if a helper hangs
    Timer {
        id: actionWatchdog
        interval: 45000
        repeat: false
        running: captureTool.tempHidden
        onTriggered: {
            if (actionProc.running)
                actionProc.running = false
            captureTool.tempHidden = false
        }
    }

    Timer {
        id: refreshTimer
        interval: 400
        repeat: false
        onTriggered: captureTool.refreshStatus()
    }

    Timer {
        id: statusPoll
        interval: 1000
        running: captureTool.windowVisible
        repeat: true
        onTriggered: {
            captureTool.refreshStatus()
            if (captureTool.recording && captureTool.startedAt > 0)
                captureTool.elapsedSeconds = Math.max(0, Math.floor(Date.now() / 1000) - captureTool.startedAt)
        }
    }

    onWindowVisibleChanged: {
        if (windowVisible)
            refreshStatus()
    }

    onPanelVisibleChanged: {
        // Reopening from the tile/launcher must always bring the card back
        if (panelVisible)
            tempHidden = false
    }

    Process {
        id: actionProc
        onExited: captureTool.tempHidden = false
    }

    Process {
        id: recordProc
        onExited: refreshTimer.restart()
    }

    Process {
        id: statusProc
        command: ["sh", "-c",
            "if [ -f /tmp/hypr-wf-recorder.started ] && " +
            "[ -f /tmp/hypr-wf-recorder.pid ] && " +
            "kill -0 $(cat /tmp/hypr-wf-recorder.pid 2>/dev/null) 2>/dev/null; then " +
            "cat /tmp/hypr-wf-recorder.started; fi"]

        stdout: StdioCollector {
            onStreamFinished: {
                var value = parseInt(text.trim())
                if (!isNaN(value) && value > 0) {
                    captureTool.startedAt = value
                    captureTool.recording = true
                    captureTool.elapsedSeconds = Math.max(0, Math.floor(Date.now() / 1000) - value)
                } else {
                    captureTool.recording = false
                    captureTool.startedAt = 0
                    captureTool.elapsedSeconds = 0
                }
            }
        }
    }

    PanelWindow {
        id: win
        visible: captureTool.windowVisible
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell:capture-tool"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        mask: Region {
            item: mainCard
        }

        Item {
            id: mainCard
            x: captureTool.posX
            y: captureTool.posY
            width: 292
            height: card.implicitHeight

            property bool isDragging: false

            Binding {
                target: mainCard
                property: "x"
                value: captureTool.posX
                when: !mainCard.isDragging
            }
            Binding {
                target: mainCard
                property: "y"
                value: captureTool.posY
                when: !mainCard.isDragging
            }

            Rectangle {
                id: card
                anchors.fill: parent
                implicitHeight: layout.implicitHeight + 24
                radius: 24
                color: Root.Theme.panelColor(Root.Theme.panelBg, 0.92)
                border.width: 1
                border.color: captureTool.recording
                    ? Qt.rgba(Root.Theme.error.r, Root.Theme.error.g, Root.Theme.error.b, 0.55)
                    : Qt.rgba(Root.Theme.panelBorder.r, Root.Theme.panelBorder.g, Root.Theme.panelBorder.b, 0.65)

                Behavior on border.color { ColorAnimation { duration: 140 } }

                ColumnLayout {
                    id: layout
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    // ── Header (drag handle) ─────────────────────
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 26

                        MouseArea {
                            id: dragArea
                            anchors.fill: parent
                            anchors.rightMargin: 30
                            hoverEnabled: true
                            cursorShape: pressed ? Qt.ClosedHandCursor
                                : (containsMouse ? Qt.OpenHandCursor : Qt.ArrowCursor)
                            drag.target: mainCard
                            drag.axis: Drag.XAndYAxis

                            onPressed: mainCard.isDragging = true
                            onPositionChanged: {
                                if (drag.active) {
                                    if (!Root.GadgetsManager.isDraggingGadget) {
                                        Root.GadgetsManager.startDrag(captureTool.gadgetId, mainCard.x, mainCard.y, mainCard.width, mainCard.height, true)
                                    } else {
                                        Root.GadgetsManager.updateDrag(mainCard.x, mainCard.y, mainCard.width, mainCard.height)
                                    }
                                }
                            }
                            onReleased: {
                                var didDrag = Root.GadgetsManager.isDraggingGadget && Root.GadgetsManager.activeDragId === captureTool.gadgetId
                                var newX = didDrag ? Root.GadgetsManager.snapToGrid(mainCard.x) : Math.round(mainCard.x)
                                var newY = didDrag ? Root.GadgetsManager.snapToGrid(mainCard.y) : Math.round(mainCard.y)
                                captureTool.posX = newX
                                captureTool.posY = newY
                                Root.GadgetsManager.setPosition(captureTool.gadgetId, newX, newY)
                                mainCard.isDragging = false
                                Root.GadgetsManager.endDrag()
                            }
                            onCanceled: {
                                mainCard.isDragging = false
                                Root.GadgetsManager.endDrag()
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            spacing: 8

                            Rectangle {
                                width: 8
                                height: 8
                                radius: 4
                                color: captureTool.recording ? Root.Theme.error : Root.Theme.primary

                                SequentialAnimation on opacity {
                                    loops: Animation.Infinite
                                    running: captureTool.recording
                                    NumberAnimation { to: 0.35; duration: 650 }
                                    NumberAnimation { to: 1.0; duration: 650 }
                                }
                            }

                            Text {
                                text: captureTool.recording
                                    ? "REC " + captureTool.formatTime(captureTool.elapsedSeconds)
                                    : "Capture"
                                font.family: Root.Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: captureTool.recording ? Root.Theme.error : Root.Theme.textPrimary
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }

                            Text {
                                text: "drag_indicator"
                                font.family: Root.Theme.iconFont
                                font.pixelSize: 16
                                color: Qt.rgba(Root.Theme.textSecondary.r, Root.Theme.textSecondary.g, Root.Theme.textSecondary.b, 0.6)
                            }

                            Rectangle {
                                width: 24
                                height: 24
                                radius: 12
                                color: closeMouse.containsMouse ? Qt.rgba(255, 255, 255, 0.12) : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: "close"
                                    font.family: Root.Theme.iconFont
                                    font.pixelSize: 15
                                    color: closeMouse.containsMouse ? Root.Theme.error : Root.Theme.textSecondary
                                }

                                MouseArea {
                                    id: closeMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Root.GadgetsManager.setEnabled(captureTool.gadgetId, false)
                                }
                            }
                        }
                    }

                    // ── Screenshot row ───────────────────────────
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 8
                        rowSpacing: 8

                        CaptureToolButton {
                            Layout.fillWidth: true
                            icon: "crop"
                            label: "Area Shot"
                            onClicked: captureTool.takeShot("area")
                        }

                        CaptureToolButton {
                            Layout.fillWidth: true
                            icon: "screenshot_monitor"
                            label: "Full Shot"
                            onClicked: captureTool.takeShot("full")
                        }

                        CaptureToolButton {
                            Layout.fillWidth: true
                            icon: "videocam"
                            label: "Record Area"
                            danger: captureTool.recording
                            onClicked: captureTool.toggleRecord("region")
                        }

                        CaptureToolButton {
                            Layout.fillWidth: true
                            icon: "desktop_windows"
                            label: "Record Full"
                            danger: captureTool.recording
                            onClicked: captureTool.toggleRecord("full")
                        }
                    }

                    // ── OCR + recorder audio ─────────────────────
                    CaptureToolButton {
                        Layout.fillWidth: true
                        icon: "document_scanner"
                        label: "OCR · copy text"
                        onClicked: captureTool.runOcr()
                    }

                    CaptureToolButton {
                        Layout.fillWidth: true
                        checked: captureTool.captureAudio
                        icon: captureTool.captureAudio ? "volume_up" : "volume_off"
                        label: captureTool.captureAudio ? "PC audio · on" : "PC audio · off"
                        onClicked: captureTool.toggleAudio()
                    }

                    // ── Recording stop bar ───────────────────────
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        visible: captureTool.recording
                        radius: 15
                        color: Qt.rgba(Root.Theme.error.r, Root.Theme.error.g, Root.Theme.error.b, 0.18)
                        border.width: 1
                        border.color: Qt.rgba(Root.Theme.error.r, Root.Theme.error.g, Root.Theme.error.b, 0.45)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 6
                            spacing: 8

                            Text {
                                text: "Stop recording"
                                font.family: Root.Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: Root.Theme.error
                                Layout.fillWidth: true
                            }

                            Rectangle {
                                width: 64
                                height: 26
                                radius: 13
                                color: stopMouse.containsMouse ? Root.Theme.error : Qt.rgba(Root.Theme.error.r, Root.Theme.error.g, Root.Theme.error.b, 0.85)

                                Text {
                                    anchors.centerIn: parent
                                    text: "Stop"
                                    font.family: Root.Theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: Root.Theme.panelBg
                                }

                                MouseArea {
                                    id: stopMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: captureTool.stopRecording()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
