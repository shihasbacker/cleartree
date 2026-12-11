import QtQuick
import QtQuick.Controls

// A compact checkbox for dense lists. tick is 0 (off), 1 (on) or 2 (some).
Rectangle {
    id: root
    property int tick: 0
    signal toggled()

    implicitWidth: 16
    implicitHeight: 16
    radius: Math.min(3, theme.radius)
    color: tick > 0 ? theme.accent : "transparent"
    border.color: tick > 0 ? theme.accent : (theme.colors.dark_foreground || theme.foreground)
    border.width: 1

    Label {
        anchors.centerIn: parent
        visible: root.tick > 0
        text: root.tick === 2 ? "–" : "✓"
        color: theme.accentForeground
        font.pixelSize: 11
        font.bold: true
    }
    MouseArea {
        anchors.fill: parent
        anchors.margins: -6
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
