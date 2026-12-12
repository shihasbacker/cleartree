import QtQuick
import QtQuick.Controls
import "Format.js" as Format

// A small rounded count, SHA or tag badge: ↑3, ↓12, v1.4.0.
Rectangle {
    id: root
    property string text
    property color tone: theme.accent
    property bool monospace: false

    implicitWidth: label.implicitWidth + 12
    implicitHeight: 20
    radius: height / 2
    color: Format.tint(tone, theme.light ? 0.14 : 0.16)
    border.width: 1
    border.color: Format.tint(tone, theme.light ? 0.22 : 0.20)

    Label {
        id: label
        textFormat: Text.PlainText
        anchors.centerIn: parent
        width: Math.max(0, parent.width - 12)
        elide: Text.ElideMiddle
        horizontalAlignment: Text.AlignHCenter
        text: root.text
        color: root.tone
        font.family: root.monospace ? "monospace" : Format.uiFamily
        font.pixelSize: 11
        font.weight: root.monospace ? Font.Normal : Font.DemiBold
    }
}
