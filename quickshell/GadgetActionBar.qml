import QtQuick

// GadgetActionBar — Barra flotante de acciones (cambiar color / cerrar) para gadgets de escritorio.
// Solo visible cuando el cursor está sobre el widget; z alto y fondo en píldora para máxima legibilidad.

Rectangle {
    id: bar

    required property string gadgetId
    required property color accentColor
    property bool parentHovered: false

    readonly property bool shown: parentHovered || barHover.hovered

    anchors.top: parent.top
    anchors.right: parent.right
    anchors.margins: 8
    z: 500

    width: buttonsRow.implicitWidth + 8
    height: 30
    radius: 15

    color: Qt.rgba(Theme.panelBg.r, Theme.panelBg.g, Theme.panelBg.b, 0.90)
    border.width: 1
    border.color: Qt.rgba(Theme.panelBorder.r, Theme.panelBorder.g, Theme.panelBorder.b, 0.85)

    opacity: shown ? 1.0 : 0.0
    scale: shown ? 1.0 : 0.92
    visible: opacity > 0.01

    Behavior on opacity {
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }
    Behavior on scale {
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }

    HoverHandler {
        id: barHover
    }

    Row {
        id: buttonsRow
        anchors.centerIn: parent
        spacing: 4

        // Botón de actualizar / rotar color
        Rectangle {
            width: 24
            height: 24
            radius: 12
            color: colorMouse.containsMouse
                ? Qt.rgba(bar.accentColor.r, bar.accentColor.g, bar.accentColor.b, 0.22)
                : Qt.rgba(Theme.surfaceContainerHigh.r, Theme.surfaceContainerHigh.g, Theme.surfaceContainerHigh.b, 0.65)

            Behavior on color { ColorAnimation { duration: 120 } }

            Text {
                anchors.centerIn: parent
                text: "󰑐"
                font.family: Theme.iconFont
                font.pixelSize: 15
                color: colorMouse.containsMouse ? bar.accentColor : Theme.textPrimary
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            MouseArea {
                id: colorMouse
                anchors.fill: parent
                enabled: bar.shown
                hoverEnabled: true
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                onClicked: GadgetsManager.cycleColor(bar.gadgetId, Theme.gadgetPalette.length)
            }
        }

        // Botón de cerrar widget
        Rectangle {
            width: 24
            height: 24
            radius: 12
            color: closeMouse.containsMouse
                ? Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.24)
                : Qt.rgba(Theme.surfaceContainerHigh.r, Theme.surfaceContainerHigh.g, Theme.surfaceContainerHigh.b, 0.65)

            Behavior on color { ColorAnimation { duration: 120 } }

            Text {
                anchors.centerIn: parent
                text: "✕"
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Bold
                color: closeMouse.containsMouse ? Theme.error : Theme.textPrimary
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            MouseArea {
                id: closeMouse
                anchors.fill: parent
                enabled: bar.shown
                hoverEnabled: true
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                onClicked: GadgetsManager.setEnabled(bar.gadgetId, false)
            }
        }
    }
}
