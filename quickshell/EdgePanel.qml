import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "." as Root

// EdgePanel — Universal parent component for edge-anchored panels
// Apple Dynamic Island fluid spring physics and seamless concave shoulder silhouette
Item {
    id: edgePanel

    // ── Configuration ─────────────────────────────────────────────
    property string edge: "right" // "right" | "top" | "bottom" | "left" | "top-right" | "center"
    property real panelWidth: 310
    property real panelHeight: 450
    property int shoulderRadius: 28

    property real topMargin: (edge === "top" || edge === "top-right") ? Root.Theme.shelfHeight + 14 : 0
    property real bottomMargin: 0
    property real rightMargin: (edge === "right" || edge === "top-right") ? 16 : 0
    property real leftMargin: (edge === "left") ? 16 : 0

    property color accentColor: Root.Theme.panelBorder
    property color panelFillColor: Root.Theme.panelBg

    property bool showDim: false
    property real dimMaxOpacity: 0.45
    property bool closeOnClickOutside: true

    // Default container for caller children
    default property alias content: contentContainer.data

    signal closeRequested()
    signal closed()

    anchors.fill: parent

    // ── Criolle Pill Morphing Physics States ──────────────────────
    readonly property real _maxSlide: (edge === "right" || edge === "left") ? Math.min(72, panelWidth * 0.22)
                                    : (edge === "bottom") ? Math.min(72, panelHeight * 0.22)
                                    : (edge === "top" || edge === "top-right") ? Math.min(48, panelHeight * 0.16)
                                    : 0

    readonly property real _seedWidth: (edge === "right" || edge === "left") ? Math.min(panelWidth, 64)
                                     : (edge === "top" || edge === "top-right" || edge === "bottom") ? Math.min(panelWidth, Math.max(140, panelWidth * 0.36))
                                     : Math.min(panelWidth, Math.max(140, panelWidth * 0.38))

    readonly property real _seedHeight: (edge === "top" || edge === "top-right" || edge === "bottom") ? Math.min(panelHeight, 44)
                                      : (edge === "right" || edge === "left") ? Math.min(panelHeight, Math.max(120, panelHeight * 0.36))
                                      : Math.min(panelHeight, Math.max(56, panelHeight * 0.26))

    readonly property real _seedRadius: Math.max(shoulderRadius, Math.min(_seedWidth, _seedHeight) * 0.5)

    property real _slideOffset: _maxSlide
    property real _morphW: 0.0
    property real _morphH: 0.0
    property real _morphR: 0.0
    property real _opacity: 0.0
    property real _contentOpacity: 0.0
    property real _dimOpacity: 0.0

    // Criolle Pill Expressive Spatial Open Animation (real container morph + content fade)
    ParallelAnimation {
        id: appearAnim

        // Edge displacement glide
        NumberAnimation {
            target: edgePanel; property: "_slideOffset"
            from: edgePanel._maxSlide; to: 0.0
            duration: Root.Theme.animDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Root.Theme.curvePanelOpen
        }

        // Real container width morph with spring overshoot
        NumberAnimation {
            target: edgePanel; property: "_morphW"
            from: 0.0; to: 1.0
            duration: (edgePanel.edge === "top" || edgePanel.edge === "top-right" || edgePanel.edge === "bottom")
                      ? Root.Theme.animDuration - 30
                      : Root.Theme.animDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Root.Theme.curvePanelOpen
        }

        // Real container height morph with spring overshoot
        NumberAnimation {
            target: edgePanel; property: "_morphH"
            from: 0.0; to: 1.0
            duration: Root.Theme.animDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Root.Theme.curvePanelOpen
        }

        // Corner radius morph from pill capsule to panel shoulderRadius
        NumberAnimation {
            target: edgePanel; property: "_morphR"
            from: 0.0; to: 1.0
            duration: Root.Theme.animDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Root.Theme.curveEmphasizedDecel
        }

        // Outer surface opacity
        NumberAnimation {
            target: edgePanel; property: "_opacity"
            from: 0.0; to: 1.0
            duration: 180
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Root.Theme.curveEmphasizedDecel
        }

        // Dim backdrop fade
        NumberAnimation {
            target: edgePanel; property: "_dimOpacity"
            from: 0.0; to: edgePanel.dimMaxOpacity
            duration: Root.Theme.animDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Root.Theme.curveEmphasizedDecel
        }

        // Staggered internal content fade-in (no layout distortion)
        SequentialAnimation {
            PauseAnimation { duration: 55 }
            NumberAnimation {
                target: edgePanel; property: "_contentOpacity"
                from: 0.0; to: 1.0
                duration: 220
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Root.Theme.curveEmphasizedDecel
            }
        }
    }

    // Criolle Pill Emphasized Accel Close Animation
    SequentialAnimation {
        id: dismissAnim

        ParallelAnimation {
            // Content fades out first cleanly
            NumberAnimation {
                target: edgePanel; property: "_contentOpacity"
                to: 0.0; duration: 110
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Root.Theme.curvePanelClose
            }

            // Container morphs back into pill seed
            NumberAnimation {
                target: edgePanel; property: "_slideOffset"
                to: edgePanel._maxSlide; duration: Root.Theme.animDurationFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Root.Theme.curvePanelClose
            }
            NumberAnimation {
                target: edgePanel; property: "_morphW"
                to: 0.0; duration: Root.Theme.animDurationFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Root.Theme.curvePanelClose
            }
            NumberAnimation {
                target: edgePanel; property: "_morphH"
                to: 0.0; duration: Root.Theme.animDurationFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Root.Theme.curvePanelClose
            }
            NumberAnimation {
                target: edgePanel; property: "_morphR"
                to: 0.0; duration: Root.Theme.animDurationFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Root.Theme.curvePanelClose
            }
            NumberAnimation {
                target: edgePanel; property: "_opacity"
                to: 0.0; duration: Root.Theme.animDurationFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Root.Theme.curvePanelClose
            }
            NumberAnimation {
                target: edgePanel; property: "_dimOpacity"
                to: 0.0; duration: Root.Theme.animDurationFast
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Root.Theme.curvePanelClose
            }
        }

        ScriptAction {
            script: edgePanel.closed()
        }
    }

    function open(): void {
        dismissAnim.stop();
        appearAnim.stop();
        _slideOffset = _maxSlide;
        _morphW = 0.0;
        _morphH = 0.0;
        _morphR = 0.0;
        _opacity = 0.0;
        _contentOpacity = 0.0;
        _dimOpacity = 0.0;
        appearAnim.start();
    }

    function close(): void {
        if (!dismissAnim.running) {
            appearAnim.stop();
            dismissAnim.start();
        }
    }

    Component.onCompleted: open()

    // ── Dim overlay ───────────────────────────────────────────────
    Rectangle {
        id: dimOverlay
        anchors.fill: parent
        visible: edgePanel.showDim
        color: Qt.rgba(0, 0, 0, edgePanel._dimOpacity)
    }

    // ── Click outside handler ─────────────────────────────────────
    MouseArea {
        id: outsideDismissArea
        anchors.fill: parent
        enabled: edgePanel.closeOnClickOutside
        onClicked: edgePanel.closeRequested()
    }

    // ── Panel Container (Real Width/Height/Radius Morph) ──────────
    Item {
        id: panelCard
        width: Math.max(1, edgePanel._seedWidth + (edgePanel.panelWidth - edgePanel._seedWidth) * edgePanel._morphW)
        height: Math.max(1, edgePanel._seedHeight + (edgePanel.panelHeight - edgePanel._seedHeight) * edgePanel._morphH)
        opacity: edgePanel._opacity
        clip: true

        // Edge placement
        anchors.right: (edgePanel.edge === "right" || edgePanel.edge === "top-right") ? parent.right : undefined
        anchors.rightMargin: (edgePanel.edge === "right" || edgePanel.edge === "top-right") ? edgePanel.rightMargin : 0
        anchors.left: (edgePanel.edge === "left") ? parent.left : undefined
        anchors.leftMargin: (edgePanel.edge === "left") ? edgePanel.leftMargin : 0
        anchors.top: (edgePanel.edge === "top" || edgePanel.edge === "top-right") ? parent.top : undefined
        anchors.topMargin: (edgePanel.edge === "top" || edgePanel.edge === "top-right") ? edgePanel.topMargin : 0
        anchors.bottom: (edgePanel.edge === "bottom") ? parent.bottom : undefined
        anchors.bottomMargin: (edgePanel.edge === "bottom") ? edgePanel.bottomMargin : 0

        anchors.verticalCenter: (edgePanel.edge === "right" || edgePanel.edge === "left" || edgePanel.edge === "center") ? parent.verticalCenter : undefined
        anchors.horizontalCenter: (edgePanel.edge === "top" || edgePanel.edge === "bottom" || edgePanel.edge === "center") ? parent.horizontalCenter : undefined

        transform: Translate {
            x: (edgePanel.edge === "right") ? edgePanel._slideOffset
             : (edgePanel.edge === "left") ? -edgePanel._slideOffset
             : 0
            y: (edgePanel.edge === "top" || edgePanel.edge === "top-right") ? -edgePanel._slideOffset
             : (edgePanel.edge === "bottom") ? edgePanel._slideOffset
             : 0
        }

        // Fondo flotante unificado con esquinas redondeadas que morfan desde cápsula pill
        Rectangle {
            id: floatingCardBg
            anchors.fill: parent
            radius: Math.max(0, edgePanel._seedRadius + (edgePanel.shoulderRadius - edgePanel._seedRadius) * edgePanel._morphR)
            color: Qt.rgba(edgePanel.panelFillColor.r, edgePanel.panelFillColor.g, edgePanel.panelFillColor.b, 0.78)
            border.width: 1.5
            border.color: edgePanel.accentColor
        }

        // Prevent click-through to dismiss overlay
        MouseArea {
            anchors.fill: parent
        }

        // Clipping viewport + fixed-size content container (prevents text reflow or scale distortion)
        Item {
            id: contentClip
            anchors.fill: parent
            clip: true

            Item {
                id: contentContainer
                width: edgePanel.panelWidth
                height: edgePanel.panelHeight
                opacity: edgePanel._contentOpacity

                anchors.top: (edgePanel.edge === "top" || edgePanel.edge === "top-right") ? parent.top : undefined
                anchors.bottom: (edgePanel.edge === "bottom") ? parent.bottom : undefined
                anchors.left: (edgePanel.edge === "left") ? parent.left : undefined
                anchors.right: (edgePanel.edge === "right" || edgePanel.edge === "top-right") ? parent.right : undefined
                anchors.horizontalCenter: (edgePanel.edge === "top" || edgePanel.edge === "bottom" || edgePanel.edge === "center") ? parent.horizontalCenter : undefined
                anchors.verticalCenter: (edgePanel.edge === "right" || edgePanel.edge === "left" || edgePanel.edge === "center") ? parent.verticalCenter : undefined
            }
        }
    }
}
