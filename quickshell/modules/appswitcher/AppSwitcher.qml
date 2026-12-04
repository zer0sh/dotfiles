import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../../" as Root

Scope {
    id: root

    property bool switcherVisible: false
    property var windows: []
    property int selectedIndex: 0
    property string pendingDirection: "next"

    IpcHandler {
        target: "appswitcher"

        function next(): void {
            root.trigger("next")
        }

        function prev(): void {
            root.trigger("prev")
        }
    }

    function trigger(direction) {
        if (!switcherVisible) {
            pendingDirection = direction
            clientsProc.running = true
        } else {
            step(direction)
        }
    }

    function step(direction) {
        if (windows.length <= 1) return
        if (direction === "prev") {
            selectedIndex = (selectedIndex - 1 + windows.length) % windows.length
        } else {
            selectedIndex = (selectedIndex + 1) % windows.length
        }
    }

    function confirm() {
        if (windows.length > 0 && selectedIndex >= 0 && selectedIndex < windows.length) {
            var addr = windows[selectedIndex].address
            focusProc.command = ["hyprctl", "dispatch", "focuswindow", "address:" + addr]
            focusProc.running = true
        }
        switcherVisible = false
    }

    function cancel() {
        switcherVisible = false
    }

    function resolveIconSource(appClass) {
        var c = (appClass || "").toLowerCase()
        if (c === "zen" || c === "zen-alpha" || c === "zen-beta") {
            return "file:///usr/share/icons/Papirus/64x64/apps/zen-browser.svg"
        }
        if (c === "spotify" || c === "spotify-client" || c === "com.spotify.client") {
            return "file:///usr/share/icons/Papirus/64x64/apps/spotify.svg"
        }
        return Quickshell.iconPath(c, "application-x-executable")
    }

    Process {
        id: clientsProc
        command: ["sh", "-c", "hyprctl clients -j | jq -c 'sort_by(.focusHistoryID) | [.[] | select(.mapped == true)]'"]
        stdout: SplitParser {
            onRead: data => {
                try {
                    var list = JSON.parse(data)
                    if (!list || list.length === 0) return
                    root.windows = list
                    if (list.length === 1) {
                        root.selectedIndex = 0
                    } else if (root.pendingDirection === "prev") {
                        root.selectedIndex = list.length - 1
                    } else {
                        root.selectedIndex = 1
                    }
                    root.switcherVisible = true
                } catch (e) {
                    console.log("AppSwitcher parse error:", e)
                }
            }
        }
    }

    Process {
        id: focusProc
    }

    PanelWindow {
        id: overlay
        visible: root.switcherVisible
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.switcherVisible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "quickshell-appswitcher"

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.40)

            MouseArea {
                anchors.fill: parent
                onClicked: root.cancel()
            }
        }

        FocusScope {
            id: keyScope
            anchors.fill: parent
            focus: root.switcherVisible

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    root.cancel()
                    event.accepted = true
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    root.confirm()
                    event.accepted = true
                } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) {
                    root.step("next")
                    event.accepted = true
                } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) {
                    root.step("prev")
                    event.accepted = true
                }
            }

            Keys.onReleased: event => {
                if (event.key === Qt.Key_Super_L || event.key === Qt.Key_Super_R || event.key === Qt.Key_Meta) {
                    root.confirm()
                    event.accepted = true
                }
            }
        }

        Rectangle {
            id: container
            anchors.centerIn: parent
            width: Math.min(parent.width - 80, cardRow.implicitWidth + 20)
            height: cardRow.implicitHeight + 24
            radius: Root.Theme.radiusLarge
            color: Root.Theme.panelBg
            border.width: 1
            border.color: Root.Theme.panelBorder

            Behavior on scale {
                NumberAnimation {
                    duration: Root.Theme.animDurationFast
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Root.Theme.curveEmphasizedDecel
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: {} // prevent click-through to backdrop
            }

            Flickable {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                anchors.topMargin: 12
                anchors.bottomMargin: 12
                contentWidth: cardRow.implicitWidth
                contentHeight: cardRow.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    id: cardRow
                    spacing: 12

                    Repeater {
                        model: root.windows

                        delegate: Rectangle {
                            id: card
                            required property var modelData
                            required property int index

                            readonly property bool isSelected: index === root.selectedIndex

                            width: 184
                            height: 156
                            radius: Root.Theme.radiusSmall
                            color: isSelected ? Root.Theme.surfaceContainerHigh : Root.Theme.surfaceContainer
                            border.width: isSelected ? 2 : 1
                            border.color: isSelected ? Root.Theme.primary : Root.Theme.panelBorder

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                onEntered: root.selectedIndex = card.index
                                onClicked: {
                                    root.selectedIndex = card.index
                                    root.confirm()
                                }
                            }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 12
                                spacing: 8

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Image {
                                        anchors.centerIn: parent
                                        width: 64
                                        height: 64
                                        sourceSize.width: 64
                                        sourceSize.height: 64
                                        source: root.resolveIconSource(card.modelData.class)
                                        smooth: true
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: card.modelData.title || card.modelData.class || "Window"
                                    color: isSelected ? Root.Theme.textPrimary : Root.Theme.textSecondary
                                    font.family: Root.Theme.fontFamily
                                    font.pixelSize: Root.Theme.fontSizeSmall
                                    font.weight: isSelected ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                    horizontalAlignment: Text.AlignHCenter
                                    maximumLineCount: 1
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
