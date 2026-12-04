import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "../.." as Root

Rectangle {
    id: root

    implicitHeight: 152
    implicitWidth: 320

    property MprisPlayer _player: null
    property bool panelVisible: false
    property real livePosition: 0.0

    signal openAppRequested()

    radius: 24
    color: Qt.rgba(Root.Theme.surfaceContainer.r, Root.Theme.surfaceContainer.g, Root.Theme.surfaceContainer.b, 0.65)
    border.width: 1
    border.color: Qt.rgba(Root.Theme.panelBorder.r, Root.Theme.panelBorder.g, Root.Theme.panelBorder.b, 0.40)
    clip: true

    Process {
        id: focusPlayerProc
    }

    Process {
        id: posProc
        command: ["playerctl", "position"]
        stdout: StdioCollector {
            onStreamFinished: {
                var val = parseFloat(text.trim())
                if (!isNaN(val) && val >= 0) {
                    root.livePosition = val
                }
            }
        }
    }

    readonly property int stepIntervalMs: (_player && _player.length > 0 && ccWaveRow.barCount > 0)
        ? Math.max(1000, Math.min(15000, Math.round((_player.length * 1000) / ccWaveRow.barCount)))
        : 2000

    Timer {
        interval: root.stepIntervalMs
        running: root.panelVisible
        triggeredOnStart: true
        repeat: true
        onTriggered: {
            root._refreshPlayer()
            if (root._player && !posProc.running) {
                posProc.running = true
            }
        }
    }

    Connections {
        target: root._player
        function onPostTrackChanged() {
            if (root.panelVisible && !posProc.running) posProc.running = true
        }
        function onPlaybackStateChanged() {
            if (root.panelVisible && !posProc.running) posProc.running = true
        }
    }

    on_PlayerChanged: {
        root.livePosition = (_player && _player.position >= 0) ? _player.position : 0.0
        if (root.panelVisible && _player && !posProc.running) {
            posProc.running = true
        }
    }

    onPanelVisibleChanged: {
        if (panelVisible) {
            _refreshPlayer()
            if (_player && !posProc.running) posProc.running = true
        }
    }

    Component.onCompleted: _refreshPlayer()

    function _refreshPlayer() {
        var list = Mpris.players ? Mpris.players.values : null
        if (!list || list.length === 0) {
            _player = null
            return
        }
        for (var i = 0; i < list.length; i++) {
            var p = list[i]
            if (p && p.isPlaying) {
                _player = p
                return
            }
        }
        _player = list[0]
    }

    function playerAppTarget() {
        if (!_player) return ""
        var entry = (_player.desktopEntry || "").toLowerCase().replace(/\.desktop$/, "")
        var ident = (_player.identity || "").toLowerCase()
        if (entry) return entry
        if (ident.indexOf("zen") !== -1) return "zen"
        if (ident.indexOf("spotify") !== -1) return "spotify"
        if (ident.indexOf("firefox") !== -1) return "firefox"
        if (ident.indexOf("chrome") !== -1 || ident.indexOf("chromium") !== -1) return "google-chrome"
        if (ident.indexOf("vlc") !== -1) return "vlc"
        return ident.split(" ")[0]
    }

    function playerAppIcon() {
        if (!_player) return "open_in_new"
        var ident = (_player.identity || "").toLowerCase()
        var entry = (_player.desktopEntry || "").toLowerCase()
        if (ident.indexOf("spotify") !== -1 || entry.indexOf("spotify") !== -1) return "music_note"
        if (ident.indexOf("zen") !== -1 || entry.indexOf("zen") !== -1) return "public"
        if (ident.indexOf("firefox") !== -1 || entry.indexOf("firefox") !== -1) return "public"
        if (ident.indexOf("chrome") !== -1 || entry.indexOf("chrome") !== -1 || ident.indexOf("chromium") !== -1) return "public"
        if (ident.indexOf("vlc") !== -1 || entry.indexOf("vlc") !== -1) return "video_library"
        return "open_in_new"
    }

    function openPlayerApp() {
        if (!_player) return

        try {
            if (_player.canRaise) _player.raise()
        } catch (e) {}

        var target = playerAppTarget()
        var title = _player.trackTitle || ""

        focusPlayerProc.command = [
            "/home/zero/.config/quickshell/scripts/focus-player.sh",
            target,
            title
        ]
        focusPlayerProc.running = true

        root.openAppRequested()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 8

        // Top Row: Album Art + Track Info + App Link Button
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            // Circular Album Art
            Root.CircularArt {
                Layout.preferredWidth: 52
                Layout.preferredHeight: 52
                sourceUrl: _player ? _player.trackArtUrl : ""
                fallbackIcon: "music_note"
                fallbackFont: Root.Theme.iconFont
                fallbackPixelSize: 26
                fallbackColor: Root.Theme.textSecondary
                backgroundColor: Qt.rgba(255, 255, 255, 0.10)
                borderWidth: 1
                borderColor: Qt.rgba(Root.Theme.primary.r, Root.Theme.primary.g, Root.Theme.primary.b, 0.45)

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    onClicked: root.openPlayerApp()
                }
            }

            // Track info (clickable to focus app)
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 48

                ColumnLayout {
                    anchors.fill: parent
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3

                    Text {
                        text: _player && _player.trackTitle !== "" ? _player.trackTitle : "No track playing"
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: Root.Theme.textPrimary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Text {
                        text: _player && _player.trackArtist !== "" ? _player.trackArtist : (_player ? _player.identity : "Media")
                        font.family: Root.Theme.fontFamily
                        font.pixelSize: 12
                        color: Root.Theme.textSecondary
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    onClicked: root.openPlayerApp()
                }
            }

            // App Link / Open Button
            Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                radius: 17
                visible: _player !== null
                color: linkMA.containsMouse ? Qt.rgba(255, 255, 255, 0.18) : Qt.rgba(255, 255, 255, 0.08)
                border.width: 1
                border.color: linkMA.containsMouse ? Root.Theme.primary : Qt.rgba(255, 255, 255, 0.14)

                Behavior on color { ColorAnimation { duration: Root.Theme.animDurationFast } }
                Behavior on border.color { ColorAnimation { duration: Root.Theme.animDurationFast } }

                Text {
                    anchors.centerIn: parent
                    text: "open_in_new"
                    font.family: Root.Theme.iconFont
                    font.pixelSize: 18
                    color: linkMA.containsMouse ? Root.Theme.primary : Root.Theme.textPrimary
                    Behavior on color { ColorAnimation { duration: Root.Theme.animDurationFast } }
                }

                MouseArea {
                    id: linkMA
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    onClicked: root.openPlayerApp()
                }
            }
        }

        // Waveform Progress Bar (matching Launcher /music mini-player)
        Item {
            id: musicProgressTrack
            Layout.fillWidth: true
            height: 22
            visible: _player !== null && _player.length > 0

            readonly property real effectivePos: root.livePosition > 0 ? root.livePosition : (_player ? _player.position : 0)
            readonly property real progress: (_player && _player.length > 0)
                ? Math.min(Math.max(effectivePos / _player.length, 0.0), 1.0)
                : 0.0
            readonly property bool isPlaying: _player !== null && (_player.isPlaying || _player.playbackState === MprisPlaybackState.Playing)
            property real wavePhase: 0.0

            NumberAnimation on wavePhase {
                running: musicProgressTrack.isPlaying && root.panelVisible
                from: 0
                to: Math.PI * 2
                duration: 1400
                loops: Animation.Infinite
            }

            Row {
                id: ccWaveRow
                anchors.centerIn: parent
                width: parent.width
                height: parent.height
                spacing: 3

                readonly property int barCount: Math.max(12, Math.floor((width + spacing) / (3 + spacing)))

                Repeater {
                    model: ccWaveRow.barCount

                    Rectangle {
                        required property int index
                        readonly property real frac: ccWaveRow.barCount > 1 ? index / (ccWaveRow.barCount - 1) : 0
                        readonly property bool played: frac <= musicProgressTrack.progress
                        readonly property real baseAmp: 0.32 + 0.52 * Math.abs(Math.sin(index * 1.37 + 0.5) * Math.cos(index * 0.63))
                        readonly property real animAmp: musicProgressTrack.isPlaying
                            ? (0.18 * Math.sin(musicProgressTrack.wavePhase + index * 0.75))
                            : 0.0

                        width: 3
                        height: Math.max(4, Math.min(musicProgressTrack.height, musicProgressTrack.height * (baseAmp + animAmp)))
                        anchors.verticalCenter: parent.verticalCenter
                        radius: 1.5
                        color: played ? Root.Theme.primary : Qt.rgba(255, 255, 255, 0.18)

                        Behavior on color { ColorAnimation { duration: 120 } }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: function(mouse) {
                    if (root._player && root._player.length > 0 && root._player.canSeek) {
                        var frac = Math.max(0, Math.min(1, mouse.x / width))
                        var targetPos = frac * root._player.length
                        root._player.position = targetPos
                        root.livePosition = targetPos
                    }
                }
            }
        }

        // Bottom Controls Row
        RowLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignHCenter
            spacing: 16

            Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                radius: 17
                color: prevMA.containsMouse ? Qt.rgba(255, 255, 255, 0.12) : "transparent"
                Behavior on color { ColorAnimation { duration: Root.Theme.animDurationFast } }

                Text {
                    anchors.centerIn: parent
                    text: "skip_previous"
                    font.family: Root.Theme.iconFont
                    font.pixelSize: 22
                    color: _player && _player.canGoPrevious ? Root.Theme.textPrimary : Root.Theme.textDisabled
                }

                MouseArea {
                    id: prevMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (_player) _player.previous()
                }
            }

            Rectangle {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                radius: 20
                color: playMA.containsMouse ? Root.Theme.primaryContainer : Root.Theme.primary
                Behavior on color { ColorAnimation { duration: Root.Theme.animDurationFast } }

                Text {
                    anchors.centerIn: parent
                    text: _player && _player.playbackState === MprisPlaybackState.Playing ? "pause" : "play_arrow"
                    font.family: Root.Theme.iconFont
                    font.pixelSize: 24
                    color: Root.Theme.tileActiveText
                }

                MouseArea {
                    id: playMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (_player) _player.togglePlaying()
                }
            }

            Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                radius: 17
                color: nextMA.containsMouse ? Qt.rgba(255, 255, 255, 0.12) : "transparent"
                Behavior on color { ColorAnimation { duration: Root.Theme.animDurationFast } }

                Text {
                    anchors.centerIn: parent
                    text: "skip_next"
                    font.family: Root.Theme.iconFont
                    font.pixelSize: 22
                    color: _player && _player.canGoNext ? Root.Theme.textPrimary : Root.Theme.textDisabled
                }

                MouseArea {
                    id: nextMA
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (_player) _player.next()
                }
            }
        }
    }
}
