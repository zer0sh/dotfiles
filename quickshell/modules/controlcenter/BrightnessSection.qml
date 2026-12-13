import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../.." as Root

// Circular Brightness Controller (Material You Pixel style)
Item {
    id: root

    implicitWidth: 94
    implicitHeight: 94

    readonly property real brightness: Root.BrightnessService.brightness
    readonly property bool brightnessAvailable: Root.BrightnessService.available
    readonly property bool isMuted: Root.BrightnessService.isMuted

    function setBrightness(value) {
        Root.BrightnessService.setBrightness(value);
    }

    function toggleMute() {
        Root.BrightnessService.toggleMute();
    }

    function brightnessIcon(level, muted) {
        if (muted || level < 0.02) return "brightness_low";
        if (level < 0.33) return "brightness_low";
        if (level < 0.66) return "brightness_medium";
        return "brightness_high";
    }

    visible: root.brightnessAvailable

    CircularSlider {
        anchors.centerIn: parent
        value: root.brightness
        muted: root.isMuted
        icon: root.brightnessIcon(root.brightness, root.isMuted)
        label: "Screen"
        onValueModified: (val) => root.setBrightness(val)
        onIconClicked: root.toggleMute()
    }
}
