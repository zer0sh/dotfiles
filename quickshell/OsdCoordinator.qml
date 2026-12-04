pragma Singleton
import QtQuick

// Event-driven vertical stack coordinator for top-center OSDs and notification toasts.
// Prevents overlapping overlays when volume, track changes, status toggles, and device toasts fire together.
QtObject {
    id: coord

    readonly property int gap: 10

    property bool volumeActive: false
    property real volumeHeight: 52

    property bool brightnessActive: false
    property real brightnessHeight: 52

    property bool micActive: false
    property real micHeight: 52

    property bool statusActive: false
    property real statusHeight: 52

    property bool cameraActive: false
    property real cameraHeight: 96

    property bool musicActive: false
    property real musicHeight: 86

    // Returns vertical pixel offset below the base shelf margin for the given overlay slot.
    function offsetFor(slot) {
        var y = 0
        if (slot === "volume") return y
        if (volumeActive) y += Math.max(40, volumeHeight) + gap

        if (slot === "brightness") return y
        if (brightnessActive) y += Math.max(40, brightnessHeight) + gap

        if (slot === "mic") return y
        if (micActive) y += Math.max(40, micHeight) + gap

        if (slot === "status") return y
        if (statusActive) y += Math.max(40, statusHeight) + gap

        if (slot === "camera") return y
        if (cameraActive) y += Math.max(60, cameraHeight) + gap

        if (slot === "music") return y
        if (musicActive) y += Math.max(60, musicHeight) + gap

        return y
    }
}
