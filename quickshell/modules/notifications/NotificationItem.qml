import QtQuick
import QtQuick.Layouts
import "../.." as Root

// Notification card — MD3 / Android 16 style
// Used by NotificationCenter's ListView
Item {
    id: notifItem

    // Properties set by the ListView delegate
    property int notifId: 0
    property string appName: ""
    property string summary: ""
    property string body: ""
    property string urgency: "NORMAL"
    property int timestamp: 0
    property string timeAgo: ""

    signal dismissed(int notifId)

    width: parent ? parent.width : 440
    height: card.height + 10

    readonly property bool isHighlighted: cardHover.containsMouse || dismissArea.containsMouse

    // Concentric Halo Glow (aligned with PowerMenu)
    Rectangle {
        id: itemHalo
        anchors.centerIn: card
        width: card.width + 6
        height: card.height + 6
        radius: card.radius + 3
        z: 0
        color: (urgency === "CRITICAL")
            ? Qt.rgba(Root.Theme.error.r, Root.Theme.error.g, Root.Theme.error.b, 0.28)
            : Qt.rgba(Root.Theme.primary.r, Root.Theme.primary.g, Root.Theme.primary.b, 0.28)
        border.width: 1
        border.color: (urgency === "CRITICAL") ? Root.Theme.error : Root.Theme.primary
        opacity: notifItem.isHighlighted ? 1.0 : 0.0
        scale: notifItem.isHighlighted ? 1.0 : 0.94

        Behavior on opacity { NumberAnimation { duration: 150 } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }

    Rectangle {
        id: card
        z: 1
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: Root.Theme.paddingNormal
        anchors.rightMargin: Root.Theme.paddingNormal
        height: cardContent.implicitHeight + 24  // 12 top + 12 bottom
        radius: 24
        color: notifItem.isHighlighted
            ? ((urgency === "CRITICAL")
                ? Qt.rgba(Root.Theme.error.r, Root.Theme.error.g, Root.Theme.error.b, 0.22)
                : Qt.rgba(Root.Theme.primary.r, Root.Theme.primary.g, Root.Theme.primary.b, 0.22))
            : Qt.rgba(Root.Theme.surfaceContainer.r, Root.Theme.surfaceContainer.g, Root.Theme.surfaceContainer.b, 0.60)
        border.width: 1.5
        border.color: (urgency === "CRITICAL")
            ? Root.Theme.error
            : (notifItem.isHighlighted
                ? Root.Theme.primary
                : Qt.rgba(Root.Theme.panelBorder.r, Root.Theme.panelBorder.g, Root.Theme.panelBorder.b, 0.35))
        Behavior on color { ColorAnimation { duration: 150 } }
        Behavior on border.color { ColorAnimation { duration: 150 } }

        MouseArea {
            id: cardHover
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            z: 0
        }

        ColumnLayout {
            id: cardContent
            z: 1
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.topMargin: 12
            anchors.bottomMargin: 12
            spacing: 6

            // ── Header: app name · time · dismiss ────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                // Urgency dot
                Rectangle {
                    visible: urgency === "CRITICAL"
                    width: 8; height: 8; radius: 4
                    color: Root.Theme.error
                    Layout.alignment: Qt.AlignVCenter
                }

                // App name
                Text {
                    text: appName
                    color: Root.Theme.primary
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: Root.Theme.fontSizeXS
                    font.weight: Font.DemiBold
                    font.capitalization: Font.AllUppercase
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                // Timestamp
                Text {
                    text: timeAgo
                    color: Root.Theme.textSecondary
                    font.family: Root.Theme.fontFamily
                    font.pixelSize: Root.Theme.fontSizeXS
                    visible: timeAgo !== ""
                }

                // Dismiss button
                Rectangle {
                    width: 28; height: 28; radius: 14
                    z: 10
                    color: dismissArea.containsMouse
                        ? Qt.rgba(Root.Theme.error.r, Root.Theme.error.g, Root.Theme.error.b, 0.20)
                        : Qt.rgba(Root.Theme.surfaceContainerHigh.r, Root.Theme.surfaceContainerHigh.g, Root.Theme.surfaceContainerHigh.b, 0.55)
                    border.width: 1
                    border.color: dismissArea.containsMouse
                        ? Root.Theme.error
                        : Qt.rgba(Root.Theme.panelBorder.r, Root.Theme.panelBorder.g, Root.Theme.panelBorder.b, 0.30)
                    Behavior on color { ColorAnimation { duration: 100 } }
                    Behavior on border.color { ColorAnimation { duration: 100 } }

                    Text {
                        anchors.centerIn: parent
                        text: "󰅖"
                        color: dismissArea.containsMouse ? Root.Theme.error : Root.Theme.textSecondary
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 13
                    }

                    MouseArea {
                        id: dismissArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: notifItem.dismissed(notifItem.notifId)
                    }
                }
            }

            // ── Summary (title) ──────────────────────────────
            Text {
                text: summary
                color: Root.Theme.textPrimary
                font.family: Root.Theme.fontFamily
                font.pixelSize: Root.Theme.fontSizeNormal
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                Layout.fillWidth: true
                visible: summary !== ""
            }

            // ── Body text (3 lines max) ──────────────────────
            Text {
                text: notifItem.body || ""
                color: Root.Theme.textSecondary
                font.family: Root.Theme.fontFamily
                font.pixelSize: 15
                wrapMode: Text.WordWrap
                maximumLineCount: 3
                elide: Text.ElideRight
                Layout.fillWidth: true
                visible: body !== ""
                lineHeight: 1.3
            }

            // Bottom spacing
            Item {
                height: 2
                Layout.fillWidth: true
            }
        }
    }
}
