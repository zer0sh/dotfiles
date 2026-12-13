import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../.." as Root

// Circular Microphone Controller (Material You Pixel style)
Item {
    id: root

    signal openAudio()

    implicitWidth: 94
    implicitHeight: 94

    readonly property bool isMonitorSource: Root.AudioService.isMonitorSource
    readonly property real currentVolume: Root.AudioService.sourceVolume
    readonly property bool currentMuted: Root.AudioService.sourceMuted
    readonly property string sourceName: Root.AudioService.sourceName
    readonly property int volumePercent: Root.AudioService.sourceVolumePercent

    Process {
        id: setVolProc
    }

    Process {
        id: muteProc
        command: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"]
    }

    Timer {
        id: micVolThrottler
        interval: 30
        repeat: false
        property real targetVol: 0
        onTriggered: {
            setVolProc.command = ["wpctl", "set-volume", "--limit", "1.0", "@DEFAULT_AUDIO_SOURCE@", targetVol.toFixed(2)];
            setVolProc.running = true;
        }
    }

    function setVolume(value) {
        if (isMonitorSource) return;
        var clamped = Math.min(Math.max(value, 0.0), 1.0);
        Root.AudioService.setSourceVolume(clamped);
        micVolThrottler.targetVol = clamped;
        if (!micVolThrottler.running)
            micVolThrottler.restart();
    }

    function toggleMute() {
        if (isMonitorSource) return;
        Root.AudioService.toggleSourceMute();
        muteProc.running = true;
    }

    function micIcon(level, muted) {
        if (muted || level === 0) return "mic_off";
        return "mic";
    }

    CircularSlider {
        anchors.centerIn: parent
        value: root.currentVolume
        muted: root.currentMuted
        icon: root.micIcon(root.currentVolume, root.currentMuted)
        label: "Mic"
        onValueModified: (val) => root.setVolume(val)
        onIconClicked: root.toggleMute()
        onLabelClicked: root.openAudio()
    }
}
