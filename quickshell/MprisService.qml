pragma Singleton
import QtQuick
import Quickshell.Services.Mpris

// Centralized MPRIS media player state service.
// Unifies active player selection, playback state, and player list across OSD, Control Center, Launcher, and MediaSelector.
QtObject {
    id: svc

    signal trackOrStateChanged()

    readonly property var players: (Mpris.players && Mpris.players.values) ? Mpris.players.values : []
    readonly property bool hasPlayers: players.length > 0

    property MprisPlayer activePlayer: null
    readonly property bool isPlaying: activePlayer !== null && (activePlayer.isPlaying || activePlayer.playbackState === MprisPlaybackState.Playing)

    property Timer _discoveryTimer: Timer {
        interval: 5000
        running: true
        repeat: true
        onTriggered: svc.refresh()
    }

    property Connections _playerConn: Connections {
        target: svc.activePlayer
        function onPostTrackChanged() { svc.refresh(); svc.trackOrStateChanged(); }
        function onTrackTitleChanged() { svc.refresh(); svc.trackOrStateChanged(); }
        function onTrackArtistChanged() { svc.refresh(); svc.trackOrStateChanged(); }
        function onTrackAlbumChanged() { svc.refresh(); svc.trackOrStateChanged(); }
        function onTrackArtUrlChanged() { svc.refresh(); svc.trackOrStateChanged(); }
        function onPlaybackStateChanged() { svc.refresh(); svc.trackOrStateChanged(); }
        function onIsPlayingChanged() { svc.refresh(); svc.trackOrStateChanged(); }
    }

    Component.onCompleted: refresh()

    function refresh() {
        var list = (Mpris.players && Mpris.players.values) ? Mpris.players.values : null
        var next = null
        if (list && list.length > 0) {
            for (var i = 0; i < list.length; i++) {
                var p = list[i]
                if (p && (p.isPlaying || p.playbackState === MprisPlaybackState.Playing)) {
                    next = p
                    break
                }
            }
            if (!next) next = list[0]
        }
        if (next !== activePlayer) {
            activePlayer = next
        }
    }
}
