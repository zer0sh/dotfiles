import QtQuick
import Qt5Compat.GraphicalEffects

// Shared circular album/media artwork container using OpacityMask for true circular clipping.
Item {
    id: artRoot

    property string sourceUrl: ""
    property string fallbackIcon: "music_note"
    property string fallbackFont: ""
    property int fallbackPixelSize: 22
    property color fallbackColor: "#CCCCCC"
    property color backgroundColor: Qt.rgba(255, 255, 255, 0.10)
    property color borderColor: "transparent"
    property real borderWidth: 0

    readonly property bool hasImage: sourceUrl !== "" && artImg.status === Image.Ready

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: artRoot.hasImage ? "transparent" : artRoot.backgroundColor
    }

    Image {
        id: artImg
        anchors.fill: parent
        source: artRoot.sourceUrl
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
    }

    Rectangle {
        id: artMask
        anchors.fill: parent
        radius: width / 2
        visible: false
    }

    OpacityMask {
        anchors.fill: parent
        source: artImg
        maskSource: artMask
        visible: artRoot.hasImage
    }

    Text {
        anchors.centerIn: parent
        text: artRoot.fallbackIcon
        font.family: artRoot.fallbackFont
        font.pixelSize: artRoot.fallbackPixelSize
        color: artRoot.fallbackColor
        visible: !artRoot.hasImage
    }

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: "transparent"
        border.width: artRoot.borderWidth
        border.color: artRoot.borderColor
        visible: artRoot.borderWidth > 0
    }
}
