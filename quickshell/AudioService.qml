pragma Singleton
import QtQuick
import Quickshell.Services.Pipewire

// Centralized PipeWire audio state service.
// Keeps a single PwObjectTracker and guards against null/disconnected nodes when PipeWire restarts.
QtObject {
    id: svc

    signal defaultSinkChanged()
    signal defaultSourceChanged()

    property PwObjectTracker _tracker: PwObjectTracker {
        objects: {
            var list = []
            if (Pipewire.ready) {
                if (Pipewire.defaultAudioSink) list.push(Pipewire.defaultAudioSink)
                if (Pipewire.defaultAudioSource) list.push(Pipewire.defaultAudioSource)
            }
            return list
        }
    }

    property Connections _pwConn: Connections {
        target: Pipewire
        function onDefaultAudioSinkChanged() {
            svc.defaultSinkChanged()
        }
        function onDefaultAudioSourceChanged() {
            svc.defaultSourceChanged()
        }
    }

    readonly property var sink: Pipewire.ready ? Pipewire.defaultAudioSink : null
    readonly property var source: Pipewire.ready ? Pipewire.defaultAudioSource : null

    // ── Output (sink) ──
    readonly property real sinkVolume: (sink && sink.audio) ? sink.audio.volume : 0
    readonly property bool sinkMuted: (sink && sink.audio) ? sink.audio.muted : false
    readonly property int sinkVolumePercent: Math.round(sinkVolume * 100)
    readonly property string sinkName: (sink && sink.description) ? sink.description : "Audio Output"

    // ── Input (source) ──
    readonly property bool isMonitorSource: !source || !source.audio || source.isSink === true || source === sink || (source.name ? (source.name.endsWith(".monitor") || source.name.startsWith("alsa_output.")) : false)
    readonly property real sourceVolume: (!isMonitorSource && source && source.audio) ? source.audio.volume : 0
    readonly property bool sourceMuted: (!isMonitorSource && source && source.audio) ? source.audio.muted : true
    readonly property int sourceVolumePercent: Math.round(sourceVolume * 100)
    readonly property string sourceName: (!isMonitorSource && source && source.description) ? source.description : "Microphone"

    function setSinkVolume(value) {
        if (sink && sink.audio) {
            sink.audio.volume = value
        }
    }

    function toggleSinkMute() {
        if (sink && sink.audio) {
            sink.audio.muted = !sink.audio.muted
        }
    }

    function setSourceVolume(value) {
        if (!isMonitorSource && source && source.audio) {
            source.audio.volume = value
        }
    }

    function toggleSourceMute() {
        if (!isMonitorSource && source && source.audio) {
            source.audio.muted = !source.audio.muted
        }
    }
}
