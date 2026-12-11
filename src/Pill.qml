import QtQuick
import QtQuick.Controls

// A small rounded count or tag: ↑3, ↓12, v1.4.0.
Rectangle {
    id: root
    property string text
    property color tone: theme.accent

    implicitWidth: label.implicitWidth + 12
    implicitHeight: 18
    radius: 9
    color: Qt.rgba(tone.r, tone.g, tone.b, 0.16)

    Label {
        id: label
        anchors.centerIn: parent
        text: root.text
        color: root.tone
        font.pixelSize: 11
        font.bold: true
    }
}
