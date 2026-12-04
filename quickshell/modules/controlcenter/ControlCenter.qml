import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../.." as Root
import "../notifications" as Notifications
import "../settings" as Settings

Scope {
    id: controlCenter

    property bool panelVisible: false
    property bool _showing: false
    property bool _panelOpen: false
    property string currentPage: "main"

    property string wifiStatus: ""
    property string btDeviceName: ""
    property bool wifiEnabled: true
    property bool btEnabled: true
    property int btConnectedCount: 0
    readonly property bool dndEnabled: Notifications.NotificationService.dndEnabled
    property bool caffeineEnabled: false
    property string powerProfile: "balanced"
    property bool nightLightEnabled: false
    property string shaderName: "Off"
    readonly property bool airplaneModeEnabled: !wifiEnabled && !btEnabled
    property bool brightnessAvailable: false
    property QtObject powerMenuRef: null
    signal settingsClicked()

    property var _edgePanelRef: null

    function close(): void {
        if (_edgePanelRef) {
            _edgePanelRef.close()
        } else {
            panelVisible = false
            _showing = false
        }
    }

    onPanelVisibleChanged: {
        if (panelVisible) {
            _showing = true
            _panelOpen = true
            wifiStatusProc.running = true
            btStatusProc.running = true
            btConnectedProc.running = true
            brightnessCheckProc.running = true
            powerProfileProc.running = true
            shaderStatusProc.running = true
            caffeineCheckProc.running = true
            nightLightCheckProc.running = true
            dndCheckProc.running = true
        } else {
            if (_edgePanelRef) {
                _edgePanelRef.close()
            } else {
                _showing = false
                _panelOpen = false
                controlCenter.currentPage = "main"
            }
        }
    }

    // ── Status processes ──────────────────────────────────────────

    // WiFi: nmcli -t -f TYPE,STATE,CONNECTION device
    Process {
        id: wifiStatusProc
        command: ["nmcli", "-t", "-f", "TYPE,STATE,CONNECTION", "device"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = text.trim().split("\n");
                var found = false;
                for (var i = 0; i < lines.length; i++) {
                    // Some lines may have escaped colons; split on unescaped ":"
                    var parts = lines[i].split(":");
                    if (parts.length >= 1 && parts[0] === "wifi") {
                        found = true;
                        var state = parts.length >= 2 ? parts[1] : "";
                        var conn = parts.length >= 3 ? parts.slice(2).join(":") : "";
                        if (state === "connected" || state === "connecting (getting IP address)" || state.startsWith("connecting")) {
                            controlCenter.wifiEnabled = true;
                            controlCenter.wifiStatus = conn !== "" ? conn : "Connected";
                        } else if (state === "unavailable" || state === "unmanaged") {
                            controlCenter.wifiEnabled = false;
                            controlCenter.wifiStatus = "";
                        } else {
                            controlCenter.wifiEnabled = true;
                            controlCenter.wifiStatus = "";
                        }
                        break;
                    }
                }
                if (!found) {
                    controlCenter.wifiEnabled = false;
                    controlCenter.wifiStatus = "";
                }
            }
        }
    }

    // BT: bluetoothctl show
    Process {
        id: btStatusProc
        command: ["bluetoothctl", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                controlCenter.btEnabled = text.includes("Powered: yes");
            }
        }
    }

    // BT connected count: bluetoothctl devices Connected
    Process {
        id: btConnectedProc
        command: ["bluetoothctl", "devices", "Connected"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = text.trim().split("\n");
                var count = 0;
                var firstName = "";
                for (var i = 0; i < lines.length; i++) {
                    var trimmed = lines[i].trim();
                    if (trimmed.startsWith("Device")) {
                        count++;
                        if (firstName === "") {
                            firstName = trimmed.replace(/^Device\s+\S+\s+/, "");
                        }
                    }
                }
                controlCenter.btConnectedCount = count;
                controlCenter.btDeviceName = firstName;
            }
        }
    }

    // Brightness hardware detection
    Process {
        id: brightnessCheckProc
        command: ["brightnessctl", "--class=backlight", "-l"]
        stdout: StdioCollector {
            onStreamFinished: {
                controlCenter.brightnessAvailable = text.trim() !== ""
            }
        }
    }

    // ── Toggle actions ────────────────────────────────────────────

    // Reusable notify-send for quick toggles (Wi-Fi, BT, DND, Airplane, Caffeine)
    Process {
        id: toggleNotifyProc
    }

    function notifyChange(title, message) {
        toggleNotifyProc.command = ["/usr/bin/notify-send", title, message]
        toggleNotifyProc.running = true
    }

    Process {
        id: wifiToggleProc
        command: ["nmcli", "radio", "wifi", controlCenter.wifiEnabled ? "off" : "on"]
        onExited: wifiStatusProc.running = true
    }

    Process {
        id: btToggleProc
        command: ["bluetoothctl", "power", controlCenter.btEnabled ? "off" : "on"]
        onExited: btStatusProc.running = true
    }

    Process {
        id: airplaneWifiProc
        command: ["nmcli", "radio", "wifi", controlCenter.airplaneModeEnabled ? "on" : "off"]
        onExited: wifiStatusProc.running = true
    }

    Process {
        id: airplaneBtProc
        command: ["bluetoothctl", "power", controlCenter.airplaneModeEnabled ? "on" : "off"]
        onExited: btStatusProc.running = true
    }

    function toggleAirplane() {
        var next = !controlCenter.airplaneModeEnabled
        airplaneWifiProc.command = ["nmcli", "radio", "wifi", next ? "off" : "on"]
        airplaneBtProc.command = ["bluetoothctl", "power", next ? "off" : "on"]
        airplaneWifiProc.running = true
        airplaneBtProc.running = true
        controlCenter.wifiEnabled = !next
        controlCenter.btEnabled = !next
    }

    // Power profiles provided by power-profiles-daemon / GNOME.
    Process {
        id: powerProfileProc
        command: ["powerprofilesctl", "get"]
        Component.onCompleted: running = true
        stdout: StdioCollector {
            onStreamFinished: {
                var profile = text.trim()
                if (profile === "power-saver" || profile === "balanced" || profile === "performance")
                    controlCenter.powerProfile = profile
            }
        }
    }

    Process {
        id: setPowerProfileProc
        onExited: {
            powerProfileProc.running = true
            updateWaybar(11)
        }
    }

    property alias setPowerProfileProc: setPowerProfileProc

    function setPowerProfile(profile) {
        controlCenter.powerProfile = profile
        setPowerProfileProc.command = ["powerprofilesctl", "set", profile]
        setPowerProfileProc.running = true
    }

    function powerProfileLabel() {
        if (powerProfile === "power-saver") return "Power Saver"
        if (powerProfile === "performance") return "Performance"
        return "Balanced"
    }

    function powerProfileIcon() {
        if (powerProfile === "power-saver") return "energy_savings_leaf"
        if (powerProfile === "performance") return "speed"
        return "tune"
    }

    function cyclePowerProfile() {
        var next = "balanced"
        if (powerProfile === "balanced") next = "performance"
        else if (powerProfile === "performance") next = "power-saver"
        setPowerProfileProc.command = ["powerprofilesctl", "set", next]
        setPowerProfileProc.running = true
        powerProfile = next
    }

    Process {
        id: caffeineCheckProc
        command: ["/home/zero/.config/waybar/scripts/caffeine", "check"]
        Component.onCompleted: running = true
        onExited: (code) => {
            controlCenter.caffeineEnabled = (code === 0)
        }
    }

    Process {
        id: nightLightCheckProc
        command: ["pgrep", "-x", "hyprsunset"]
        Component.onCompleted: running = true
        onExited: (code) => {
            controlCenter.nightLightEnabled = (code === 0)
        }
    }

    Process {
        id: dndCheckProc
        command: ["/bin/sh", "-c", "test -f ~/.cache/dnd-mode"]
        Component.onCompleted: running = true
        onExited: (code) => {
            Notifications.NotificationService.dndEnabled = (code === 0)
        }
    }

    Process {
        id: dndFileProc
    }

    // Caffeine: keep the session awake while the toggle is active.
    Process {
        id: caffeineToggleProc
        command: ["/home/zero/.config/waybar/scripts/caffeine", "toggle"]
        onExited: {
            caffeineCheckProc.running = true
        }
    }

    Process {
        id: waybarSignalProc
    }

    function updateWaybar(sig) {
        waybarSignalProc.command = ["pkill", "-RTMIN+" + sig, "waybar"]
        waybarSignalProc.running = true
    }

    function toggleCaffeine() {
        controlCenter.caffeineEnabled = !controlCenter.caffeineEnabled
        caffeineToggleProc.running = true
    }

    function toggleDnd() {
        var next = !Notifications.NotificationService.dndEnabled
        setDnd(next)
    }

    function setDnd(val) {
        Notifications.NotificationService.dndEnabled = val
        if (val) {
            dndFileProc.command = ["touch", "/home/zero/.cache/dnd-mode"]
        } else {
            dndFileProc.command = ["rm", "-f", "/home/zero/.cache/dnd-mode"]
        }
        dndFileProc.running = true
        updateWaybar(1)
        updateWaybar(11)
    }

    function syncDnd() {
        dndCheckProc.running = true
        updateWaybar(1)
        updateWaybar(11)
    }

    // Night Light: toggle 100 % manual y sincrónico. Usa hyprsunset (nativo de
    // Hyprland) porque wlsunset falla en esta build ("gamma control failed").
    // hyprsunset aplica la temperatura de forma constante (sin modo automático
    // por sol). El estado del botón se controla en la UI; hyprsunset como efecto.
    Process {
        id: nightLightProc
        command: ["/bin/sh", "-c", "setsid nohup hyprsunset -t 4000 >/dev/null 2>&1 < /dev/null &"]
    }

    Process {
        id: nightLightStopProc
        command: ["/bin/sh", "-c", "pkill -x hyprsunset 2>/dev/null; true"]
    }

    Process {
        id: nightLightNotifyProc
    }

    function toggleNightLight() {
        if (controlCenter.nightLightEnabled) {
            // apagar
            nightLightStopProc.running = true
            controlCenter.nightLightEnabled = false
            nightLightNotifyProc.command = ["qs", "ipc", "call", "osd", "notify", "󰖔|NIGHT LIGHT|OFF|secondary"]
        } else {
            // encender
            nightLightProc.running = true
            controlCenter.nightLightEnabled = true
            nightLightNotifyProc.command = ["qs", "ipc", "call", "osd", "notify", "󰖔|NIGHT LIGHT|ON (4000K)|primary"]
        }
        nightLightNotifyProc.running = true
        updateWaybar(9)
    }

    Process {
        id: shaderStatusProc
        command: ["/home/zero/.config/hypr/scripts/filter", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                var result = text.trim()
                if (result.indexOf("Active filter:") === 0)
                    controlCenter.shaderName = result.substring("Active filter:".length).trim()
                else if (result.indexOf("Filtro activo:") === 0)
                    controlCenter.shaderName = result.substring("Filtro activo:".length).trim()
                else
                    controlCenter.shaderName = "Off"
            }
        }
    }

    function shaderLabel() {
        if (shaderName === "Off" || shaderName === "" || shaderName === "disabled" || shaderName === "desactivado") return "Shader Off"
        if (shaderName === "Sepia Vintage") return "Sepia"
        if (shaderName === "Black and White" || shaderName === "Blanco y Negro") return "B&W"
        if (shaderName === "Film Noir") return "Noir"
        if (shaderName === "Vivid" || shaderName === "Vívido") return "Vivid"
        if (shaderName === "Vintage") return "Vintage"
        if (shaderName === "CRT Retro") return "CRT"
        if (shaderName === "CRT Soft" || shaderName === "CRT Suave") return "CRT Soft"
        if (shaderName === "Sony Trinitron") return "Trinitron"
        return shaderName
    }



    // ── Polling & background tasks ────────────────────────────────
    // Poll status every 8s while panel is visible
    Timer {
        interval: 8000
        running: controlCenter.panelVisible
        repeat: true
        onTriggered: {
            wifiStatusProc.running = true
            btStatusProc.running = true
            btConnectedProc.running = true
            brightnessCheckProc.running = true
            shaderStatusProc.running = true
        }
    }

    Process {
        id: launchWallpaperProc
        command: ["quickshell", "ipc", "call", "launcher", "wallpaper"]
    }

    Process {
        id: launchShaderProc
        command: ["quickshell", "ipc", "call", "launcher", "shader"]
    }

    Process {
        id: launchThemeProc
        command: ["quickshell", "ipc", "call", "launcher", "theme"]
    }

    // ── IPC handlers ──────────────────────────────────────────────

    IpcHandler {
        target: "controlcenter"

        function toggle(): void { controlCenter.panelVisible = !controlCenter.panelVisible }
        function show(): void { controlCenter.panelVisible = true }
        function hide(): void { controlCenter.panelVisible = false }
        function openPage(page: string): void {
            if (page === "theme") {
                controlCenter.panelVisible = false
                launchThemeProc.running = true
                return
            }
            if (page === "wallpaper") {
                controlCenter.panelVisible = false
                launchWallpaperProc.running = true
                return
            }
            if (page === "shader") {
                controlCenter.panelVisible = false
                launchShaderProc.running = true
                return
            }
            controlCenter.panelVisible = true
            controlCenter.currentPage = page
        }
        function toggleCaffeine(): void { controlCenter.toggleCaffeine() }
        function toggleNightLight(): void { controlCenter.toggleNightLight() }
        function toggleAirplane(): void { controlCenter.toggleAirplane() }
        function cyclePowerProfile(): void { controlCenter.cyclePowerProfile() }
        function toggleShader(): void {
            controlCenter.panelVisible = false
            launchShaderProc.running = true
        }
        function toggleDnd(): void { controlCenter.toggleDnd() }
        function setDnd(val: bool): void { controlCenter.setDnd(val) }
        function syncDnd(): void { controlCenter.syncDnd() }
    }

    IpcHandler {
        target: "controlcenter_shader"

        function toggle(): void {
            controlCenter.panelVisible = false
            launchShaderProc.running = true
        }
        function show(): void {
            controlCenter.panelVisible = false
            launchShaderProc.running = true
        }
    }

    IpcHandler {
        target: "controlcenter_wallpaper"

        function toggle(): void {
            controlCenter.panelVisible = false
            launchWallpaperProc.running = true
        }
    }

    IpcHandler {
        target: "controlcenter_theme"

        function toggle(): void {
            controlCenter.panelVisible = false
            launchThemeProc.running = true
        }
    }

    // ── Overlay window / panel ────────────────────────────────────

    Loader {
        active: controlCenter._showing

        sourceComponent: PanelWindow {
            id: panelWindow
            visible: true

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            WlrLayershell.namespace: "quickshell:controlcenter"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            readonly property real _maxSlide: 80.0
            readonly property real _initialScalePrimary: 0.76
            readonly property real _initialScaleSecondary: 0.86

            property real _slideY: -_maxSlide
            property real _scaleY: _initialScalePrimary
            property real _scaleX: _initialScaleSecondary
            property real _opacity: 0.0
            property real _dimOpacity: 0.0
            property real _contentScale: 0.92
            property real _contentOpacity: 0.0

            Component.onCompleted: {
                controlCenter._edgePanelRef = panelWindow;
                appearAnim.start();
            }

            function close(): void {
                if (!dismissAnim.running) {
                    appearAnim.stop();
                    dismissAnim.start();
                }
            }

            Shortcut {
                sequence: "Escape"
                onActivated: {
                    if (controlCenter.currentPage !== "main")
                        controlCenter.currentPage = "main"
                    else
                        panelWindow.close()
                }
            }

            // Expressive Spatial spring bounce
            ParallelAnimation {
                id: appearAnim

                NumberAnimation {
                    target: panelWindow; property: "_slideY"
                    from: -panelWindow._maxSlide; to: 0.0
                    duration: Root.Theme.animDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Root.Theme.curvePanelOpen
                }

                NumberAnimation {
                    target: panelWindow; property: "_scaleY"
                    from: panelWindow._initialScalePrimary; to: 1.0
                    duration: Root.Theme.animDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Root.Theme.curvePanelOpen
                }

                NumberAnimation {
                    target: panelWindow; property: "_scaleX"
                    from: panelWindow._initialScaleSecondary; to: 1.0
                    duration: Root.Theme.animDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Root.Theme.curvePanelOpen
                }

                NumberAnimation {
                    target: panelWindow; property: "_opacity"
                    from: 0.0; to: 1.0; duration: 220
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Root.Theme.curveEmphasizedDecel
                }

                NumberAnimation {
                    target: panelWindow; property: "_dimOpacity"
                    from: 0.0; to: 0.40; duration: Root.Theme.animDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Root.Theme.curveEmphasizedDecel
                }

                ParallelAnimation {
                    NumberAnimation {
                        target: panelWindow; property: "_contentScale"
                        from: 0.92; to: 1.0
                        duration: Root.Theme.animDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Root.Theme.curvePanelOpen
                    }
                    NumberAnimation {
                        target: panelWindow; property: "_contentOpacity"
                        from: 0.0; to: 1.0; duration: 220
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Root.Theme.curveEmphasizedDecel
                    }
                }
            }

            // Emphasized Accel close
            SequentialAnimation {
                id: dismissAnim
                ParallelAnimation {
                    NumberAnimation {
                        target: panelWindow; property: "_contentScale"
                        to: 0.92; duration: Root.Theme.animDurationFast
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Root.Theme.curvePanelClose
                    }
                    NumberAnimation {
                        target: panelWindow; property: "_contentOpacity"
                        to: 0.0; duration: 140
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Root.Theme.curvePanelClose
                    }
                    NumberAnimation {
                        target: panelWindow; property: "_slideY"
                        to: -panelWindow._maxSlide; duration: Root.Theme.animDurationFast
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Root.Theme.curvePanelClose
                    }
                    NumberAnimation {
                        target: panelWindow; property: "_scaleY"
                        to: panelWindow._initialScalePrimary; duration: Root.Theme.animDurationFast
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Root.Theme.curvePanelClose
                    }
                    NumberAnimation {
                        target: panelWindow; property: "_scaleX"
                        to: panelWindow._initialScaleSecondary; duration: Root.Theme.animDurationFast
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Root.Theme.curvePanelClose
                    }
                    NumberAnimation {
                        target: panelWindow; property: "_opacity"
                        to: 0.0; duration: Root.Theme.animDurationFast
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Root.Theme.curvePanelClose
                    }
                    NumberAnimation {
                        target: panelWindow; property: "_dimOpacity"
                        to: 0.0; duration: Root.Theme.animDurationFast
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Root.Theme.curvePanelClose
                    }
                }
                ScriptAction {
                    script: {
                        controlCenter._edgePanelRef = null
                        controlCenter.panelVisible = false
                        controlCenter._showing = false
                        controlCenter._panelOpen = false
                        controlCenter.currentPage = "main"
                    }
                }
            }

            // Fondo semitransparente oscuro con clic exterior para cerrar
            Rectangle {
                id: backgroundDimRect
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, panelWindow._dimOpacity)

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (controlCenter.currentPage !== "main")
                            controlCenter.currentPage = "main"
                        else
                            panelWindow.close()
                    }
                }
            }

            // ── Contenedor Flotante Estilo Isla Superior ──
            Item {
                id: floatingCardWrapper
                z: 10
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: Root.Theme.shelfHeight + 14
                width: Root.Theme.panelWidth
                height: pageContainer.height + 32
                opacity: panelWindow._opacity

                Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

                transformOrigin: Item.Top
                transform: [
                    Translate {
                        y: (appearAnim.running || dismissAnim.running) ? panelWindow._slideY : 0.0
                    },
                    Scale {
                        origin.x: floatingCardWrapper.width / 2
                        origin.y: 0
                        xScale: (appearAnim.running || dismissAnim.running) ? panelWindow._scaleX : 1.0
                        yScale: (appearAnim.running || dismissAnim.running) ? panelWindow._scaleY : 1.0
                    }
                ]

                // Fondo flotante unificado simétrico
                Rectangle {
                    id: floatingCardBg
                    anchors.fill: parent
                    radius: 28
                    color: Qt.rgba(Root.Theme.panelBg.r, Root.Theme.panelBg.g, Root.Theme.panelBg.b, 0.78)
                    border.width: 1.5
                    border.color: Qt.rgba(Root.Theme.panelBorder.r, Root.Theme.panelBorder.g, Root.Theme.panelBorder.b, 0.60)
                }

                Item {
                    id: panel
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    anchors.topMargin: 16
                    anchors.bottomMargin: 16
                    clip: true

                    // Bloquear clics para que no lleguen al fondo
                    MouseArea {
                        anchors.fill: parent
                    }

                    Item {
                        id: pageContainer
                        width: panel.width
                        height: mainPage.height
                        anchors.top: parent.top
                        scale: panelWindow._contentScale
                        opacity: panelWindow._contentOpacity

                    // MAIN PAGE
                    Item {
                        id: mainPage
                        width: pageContainer.width
                        height: mainContent.implicitHeight + Root.Theme.spacingLarge * 2
                        x: controlCenter.currentPage === "main" ? 0 : -pageContainer.width
                        opacity: controlCenter.currentPage === "main" ? 1.0 : 0.0
                        visible: opacity > 0.001

                        Behavior on x {
                            NumberAnimation {
                                duration: Root.Theme.animDuration
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Root.Theme.curveEmphasizedDecel
                            }
                        }
                        Behavior on opacity {
                            NumberAnimation {
                                duration: Root.Theme.animDuration
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Root.Theme.curveEmphasizedDecel
                            }
                        }

                        ColumnLayout {
                            id: mainContent
                            anchors {
                                left: parent.left
                                right: parent.right
                                top: parent.top
                                leftMargin: 20
                                rightMargin: 20
                                topMargin: 20
                            }
                            spacing: 18

                            // Header with user info + power button
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                                Item {
                                    Layout.preferredWidth: 46
                                    Layout.preferredHeight: 46

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: width / 2
                                        color: Root.Theme.surfaceContainerHigh
                                    }

                                    Image {
                                        id: ccAvatarImg
                                        anchors.fill: parent
                                        source: Settings.ProfileService.avatarUrl
                                        cache: false
                                        fillMode: Image.PreserveAspectCrop
                                        visible: false
                                    }

                                    Rectangle {
                                        id: ccAvatarMask
                                        anchors.fill: parent
                                        radius: width / 2
                                        visible: false
                                    }

                                    OpacityMask {
                                        anchors.fill: parent
                                        source: ccAvatarImg
                                        maskSource: ccAvatarMask
                                    }
                                }

                                ColumnLayout {
                                    spacing: 1

                                    Text {
                                        text: Settings.ProfileService.displayName
                                        font.family: Root.Theme.fontFamily
                                        font.pixelSize: 16
                                        font.weight: Font.DemiBold
                                        color: Root.Theme.textPrimary
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        text: "Welcome back"
                                        font.family: Root.Theme.fontFamily
                                        font.pixelSize: 13
                                        color: Root.Theme.textSecondary
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                Rectangle {
                                    Layout.preferredWidth: 40
                                    Layout.preferredHeight: 40
                                    radius: 20
                                    color: settingsBtn.containsMouse ? Root.Theme.surfaceContainerHigh : "transparent"
                                    Behavior on color { ColorAnimation { duration: Root.Theme.animDurationFast } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "settings"
                                        font.family: Root.Theme.iconFont
                                        font.pixelSize: 22
                                        color: Root.Theme.textPrimary
                                    }

                                    MouseArea {
                                        id: settingsBtn
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: controlCenter.settingsClicked()
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 40
                                    Layout.preferredHeight: 40
                                    radius: 20
                                    color: powerBtn.containsMouse ? Root.Theme.surfaceContainerHigh : "transparent"
                                    Behavior on color { ColorAnimation { duration: Root.Theme.animDurationFast } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "power_settings_new"
                                        font.family: Root.Theme.iconFont
                                        font.pixelSize: 22
                                        color: Root.Theme.textPrimary
                                    }

                                    MouseArea {
                                        id: powerBtn
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: { if (controlCenter.powerMenuRef) controlCenter.powerMenuRef.menuOpen = !controlCenter.powerMenuRef.menuOpen }
                                    }
                                }
                            }

                            // Middle Row: Analog Clock (left) + Quick Toggles (center) + Vertical Sliders (right)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 20

                                AnalogClockWidget {
                                    Layout.preferredWidth: 180
                                    Layout.fillHeight: true
                                }

                                // Quick Toggles Grid (4 columns x 3 rows = 12 buttons)
                                GridLayout {
                                    columns: 4
                                    columnSpacing: 16
                                    rowSpacing: 14
                                    Layout.preferredWidth: 440
                                    Layout.fillWidth: true

                                    CircleToggle {
                                        Layout.fillWidth: true
                                        active: controlCenter.wifiEnabled
                                        icon: controlCenter.wifiEnabled ? "wifi" : "wifi_off"
                                        label: (controlCenter.wifiEnabled && controlCenter.wifiStatus !== "") ? controlCenter.wifiStatus : "Wi-Fi"
                                        hasDetail: true
                                        onClicked: {
                                            wifiToggleProc.running = true
                                            if (controlCenter.wifiEnabled)
                                                 notifyChange("Wi-Fi", "Wi-Fi turned off")
                                            else
                                                 notifyChange("Wi-Fi", "Wi-Fi turned on")
                                        }
                                        onDetailClicked: controlCenter.currentPage = "wifi"
                                    }

                                    CircleToggle {
                                        Layout.fillWidth: true
                                        active: controlCenter.btEnabled
                                        icon: controlCenter.btEnabled ? "bluetooth" : "bluetooth_disabled"
                                        label: (controlCenter.btEnabled && controlCenter.btDeviceName !== "") ? controlCenter.btDeviceName : "Bluetooth"
                                        hasDetail: true
                                        onClicked: {
                                            btToggleProc.running = true
                                            if (controlCenter.btEnabled)
                                                notifyChange("Bluetooth", "Bluetooth turned off")
                                            else
                                                notifyChange("Bluetooth", "Bluetooth turned on")
                                        }
                                        onDetailClicked: controlCenter.currentPage = "bluetooth"
                                    }

                                    CircleToggle {
                                        Layout.fillWidth: true
                                        active: controlCenter.dndEnabled
                                        icon: "do_not_disturb_on"
                                        label: "DND"
                                        onClicked: controlCenter.toggleDnd()
                                    }

                                    CircleToggle {
                                        Layout.fillWidth: true
                                        active: controlCenter.airplaneModeEnabled
                                        icon: "airplanemode_active"
                                        label: "Airplane"
                                        onClicked: controlCenter.toggleAirplane()
                                    }

                                    CircleToggle {
                                        Layout.fillWidth: true
                                        active: controlCenter.caffeineEnabled
                                        icon: "coffee"
                                        label: "Caffeine"
                                        onClicked: controlCenter.toggleCaffeine()
                                    }

                                    CircleToggle {
                                        Layout.fillWidth: true
                                        active: controlCenter.powerProfile === "performance"
                                        icon: controlCenter.powerProfileIcon()
                                        label: controlCenter.powerProfileLabel()
                                        onClicked: controlCenter.cyclePowerProfile()
                                    }

                                    CircleToggle {
                                        Layout.fillWidth: true
                                        active: controlCenter.nightLightEnabled
                                        icon: controlCenter.nightLightEnabled ? "bedtime" : "wb_sunny"
                                        label: "Night Light"
                                        onClicked: controlCenter.toggleNightLight()
                                    }

                                    CircleToggle {
                                        Layout.fillWidth: true
                                        active: controlCenter.shaderName !== "Off" && controlCenter.shaderName !== "disabled" && controlCenter.shaderName !== "desactivado"
                                        icon: "auto_fix_high"
                                        label: controlCenter.shaderLabel()
                                        onClicked: {
                                            controlCenter.panelVisible = false
                                            launchShaderProc.running = true
                                        }
                                    }

                                    CircleToggle {
                                        Layout.fillWidth: true
                                        active: true
                                        icon: "volume_up"
                                        label: "Audio"
                                        hasDetail: true
                                        onClicked: controlCenter.currentPage = "audio"
                                        onDetailClicked: controlCenter.currentPage = "audio"
                                    }

                                    CircleToggle {
                                        Layout.fillWidth: true
                                        active: true
                                        icon: "palette"
                                        label: "Theme"
                                        onClicked: {
                                            controlCenter.panelVisible = false
                                            launchThemeProc.running = true
                                        }
                                    }

                                    CircleToggle {
                                        Layout.fillWidth: true
                                        active: true
                                        icon: "battery_full"
                                        label: "Energy"
                                        hasDetail: true
                                        onClicked: controlCenter.currentPage = "battery"
                                        onDetailClicked: controlCenter.currentPage = "battery"
                                    }

                                    CircleToggle {
                                        Layout.fillWidth: true
                                        active: true
                                        icon: "wallpaper"
                                        label: "Wallpaper"
                                        onClicked: {
                                            controlCenter.panelVisible = false
                                            launchWallpaperProc.running = true
                                        }
                                    }
                                }

                                // Circular Controllers Card (Glassmorphic card matching AnalogClockWidget and WeatherWidget)
                                Rectangle {
                                    Layout.fillHeight: true
                                    Layout.preferredWidth: 128
                                    radius: 24
                                    color: Qt.rgba(255, 255, 255, 0.08)
                                    border.width: 1
                                    border.color: Qt.rgba(255, 255, 255, 0.14)
                                    clip: true

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 4

                                        VolumeSection {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            Layout.alignment: Qt.AlignHCenter
                                            onOpenAudio: {
                                                audioSubPage.currentTab = "outputs"
                                                controlCenter.currentPage = "audio"
                                            }
                                        }

                                        MicSection {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            Layout.alignment: Qt.AlignHCenter
                                            onOpenAudio: {
                                                audioSubPage.currentTab = "inputs"
                                                controlCenter.currentPage = "audio"
                                            }
                                        }

                                        BrightnessSection {
                                            visible: controlCenter.brightnessAvailable
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            Layout.alignment: Qt.AlignHCenter
                                        }
                                    }
                                }
                            }

                            // Bottom Row: Music Player (left) + Weather Widget (right)
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 18

                                MusicSection {
                                    Layout.fillWidth: true
                                    panelVisible: controlCenter.panelVisible && controlCenter.currentPage === "main"
                                    onOpenAppRequested: controlCenter.panelVisible = false
                                }

                                WeatherWidget {
                                    Layout.preferredWidth: 200
                                    Layout.fillHeight: true
                                }
                            }
                        }
                    }

                    // WIFI SUB-PAGE
                    WifiSection {
                        width: pageContainer.width
                        height: pageContainer.height
                        controlCenterRef: controlCenter
                        x: controlCenter.currentPage === "wifi" ? 0 : pageContainer.width
                        opacity: controlCenter.currentPage === "wifi" ? 1.0 : 0.0
                        visible: opacity > 0.001

                        Behavior on x {
                            NumberAnimation {
                                duration: Root.Theme.animDuration
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Root.Theme.curveEmphasizedDecel
                            }
                        }
                        Behavior on opacity {
                            NumberAnimation {
                                duration: Root.Theme.animDuration
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Root.Theme.curveEmphasizedDecel
                            }
                        }

                        onBack: {
                            controlCenter.currentPage = "main"
                            wifiStatusProc.running = true
                        }
                    }

                    // BLUETOOTH SUB-PAGE
                    BluetoothSection {
                        width: pageContainer.width
                        height: pageContainer.height
                        controlCenterRef: controlCenter
                        x: controlCenter.currentPage === "bluetooth" ? 0 : pageContainer.width
                        opacity: controlCenter.currentPage === "bluetooth" ? 1.0 : 0.0
                        visible: opacity > 0.001

                        Behavior on x {
                            NumberAnimation {
                                duration: Root.Theme.animDuration
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Root.Theme.curveEmphasizedDecel
                            }
                        }
                        Behavior on opacity {
                            NumberAnimation {
                                duration: Root.Theme.animDuration
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Root.Theme.curveEmphasizedDecel
                            }
                        }

                        onBack: {
                            controlCenter.currentPage = "main"
                            btStatusProc.running = true
                            btConnectedProc.running = true
                        }
                    }

                    // AUDIO SUB-PAGE
                    AudioSection {
                        id: audioSubPage
                        width: pageContainer.width
                        height: pageContainer.height
                        x: controlCenter.currentPage === "audio" ? 0 : pageContainer.width
                        opacity: controlCenter.currentPage === "audio" ? 1.0 : 0.0
                        visible: opacity > 0.001

                        Behavior on x {
                            NumberAnimation {
                                duration: Root.Theme.animDuration
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Root.Theme.curveEmphasizedDecel
                            }
                        }
                        Behavior on opacity {
                            NumberAnimation {
                                duration: Root.Theme.animDuration
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Root.Theme.curveEmphasizedDecel
                            }
                        }

                        onBack: {
                            controlCenter.currentPage = "main"
                        }
                    }




                    // BATTERY SUB-PAGE
                    BatterySection {
                        width: pageContainer.width
                        height: pageContainer.height
                        controlCenterRef: controlCenter
                        x: controlCenter.currentPage === "battery" ? 0 : pageContainer.width
                        opacity: controlCenter.currentPage === "battery" ? 1.0 : 0.0
                        visible: opacity > 0.001

                        Behavior on x {
                            NumberAnimation {
                                duration: Root.Theme.animDuration
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Root.Theme.curveEmphasizedDecel
                            }
                        }
                        Behavior on opacity {
                            NumberAnimation {
                                duration: Root.Theme.animDuration
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Root.Theme.curveEmphasizedDecel
                            }
                        }

                        onBack: {
                            controlCenter.currentPage = "main"
                        }
                    }
                }
            }
        }
    }
}
}
