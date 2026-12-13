import QtQuick
import Quickshell
import Quickshell.Wayland

// GadgetDragGrid — Cuadrícula de puntos y guías de alineación al arrastrar widgets.
// 100% click-through (mask vacía) para no interferir con el arrastre.

PanelWindow {
    id: win

    visible: gridRoot.opacity > 0.01 || GadgetsManager.isDraggingGadget
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: GadgetsManager.activeDragIsOverlay ? WlrLayer.Top : WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell:gadget-drag-grid"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    mask: Region {}

    Item {
        id: gridRoot
        anchors.fill: parent
        opacity: GadgetsManager.isDraggingGadget ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation {
                duration: 140
                easing.type: Easing.OutCubic
            }
        }

        readonly property int snapX: GadgetsManager.snapToGrid(GadgetsManager.activeDragX)
        readonly property int snapY: GadgetsManager.snapToGrid(GadgetsManager.activeDragY)
        readonly property real targetW: Math.max(40, GadgetsManager.activeDragWidth)
        readonly property real targetH: Math.max(40, GadgetsManager.activeDragHeight)

        // ── Cuadrícula de puntos en toda la pantalla ────────────────
        Canvas {
            id: dotCanvas
            anchors.fill: parent
            renderStrategy: Canvas.Cooperative

            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()

            Connections {
                target: Theme
                function onTextPrimaryChanged() { dotCanvas.requestPaint() }
                function onPrimaryChanged() { dotCanvas.requestPaint() }
            }

            onPaint: {
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)

                var step = GadgetsManager.gridStep
                if (step <= 0) return

                var c = Theme.textPrimary

                // Halo oscuro sutil para contraste sobre fondos claros
                ctx.fillStyle = "rgba(0, 0, 0, 0.28)"
                for (var y = step; y < height; y += step) {
                    for (var x = step; x < width; x += step) {
                        ctx.beginPath()
                        ctx.arc(x, y, 2.3, 0, Math.PI * 2)
                        ctx.fill()
                    }
                }

                // Punto principal de la cuadrícula
                ctx.fillStyle = Qt.rgba(c.r, c.g, c.b, 0.42)
                for (var y2 = step; y2 < height; y2 += step) {
                    for (var x2 = step; x2 < width; x2 += step) {
                        ctx.beginPath()
                        ctx.arc(x2, y2, 1.4, 0, Math.PI * 2)
                        ctx.fill()
                    }
                }
            }
        }

        // ── Guías de alineación horizontal y vertical (ancla superior izquierda) ──
        Rectangle {
            x: 0
            y: targetBox.y
            width: parent.width
            height: 1
            color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.28)
            visible: GadgetsManager.isDraggingGadget
        }

        Rectangle {
            x: targetBox.x
            y: 0
            width: 1
            height: parent.height
            color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.28)
            visible: GadgetsManager.isDraggingGadget
        }

        // ── Guías secundarias (borde inferior y derecho del widget) ──
        Rectangle {
            x: 0
            y: targetBox.y + targetBox.height
            width: parent.width
            height: 1
            color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.16)
            visible: GadgetsManager.isDraggingGadget
        }

        Rectangle {
            x: targetBox.x + targetBox.width
            y: 0
            width: 1
            height: parent.height
            color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.16)
            visible: GadgetsManager.isDraggingGadget
        }

        // ── Previsualización de la zona de caída ajustada a la cuadrícula ──
        Rectangle {
            id: targetBox
            x: gridRoot.snapX
            y: gridRoot.snapY
            width: gridRoot.targetW
            height: gridRoot.targetH
            radius: 22
            color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.07)
            border.width: 1.5
            border.color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.55)
            visible: GadgetsManager.isDraggingGadget

            Behavior on x {
                NumberAnimation { duration: 65; easing.type: Easing.OutCubic }
            }
            Behavior on y {
                NumberAnimation { duration: 65; easing.type: Easing.OutCubic }
            }

            // Puntos de anclaje en las 4 esquinas del área destino
            Repeater {
                model: [
                    { cx: 0, cy: 0 },
                    { cx: 1, cy: 0 },
                    { cx: 0, cy: 1 },
                    { cx: 1, cy: 1 }
                ]
                delegate: Rectangle {
                    width: 8
                    height: 8
                    radius: 4
                    color: Theme.primary
                    border.width: 1.5
                    border.color: Theme.panelBg
                    x: modelData.cx * targetBox.width - width / 2
                    y: modelData.cy * targetBox.height - height / 2
                }
            }

            // Etiqueta discreta con coordenadas (X, Y)
            Rectangle {
                anchors.left: parent.left
                anchors.bottom: parent.top
                anchors.bottomMargin: 8
                width: coordText.implicitWidth + 14
                height: 22
                radius: 11
                color: Qt.rgba(Theme.panelBg.r, Theme.panelBg.g, Theme.panelBg.b, 0.88)
                border.width: 1
                border.color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.45)

                Text {
                    id: coordText
                    anchors.centerIn: parent
                    text: gridRoot.snapX + ", " + gridRoot.snapY
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeXS
                    font.weight: Font.Medium
                    color: Theme.primary
                }
            }
        }
    }
}
