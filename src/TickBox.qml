import QtQuick
import QtQuick.Controls
import "Format.js" as Format

// A compact checkbox for dense lists. tick is 0 (off), 1 (on) or 2 (some).
Rectangle {
    id: root
    property int tick: 0
    signal toggled()

    implicitWidth: 16
    implicitHeight: 16
    radius: Math.min(3, theme.radius)
    color: tick > 0 ? theme.accent
         : area.containsMouse ? Format.hover(theme)
         : Format.inputBg(theme)
    border.color: tick > 0 ? theme.accent
                : area.containsMouse ? Format.muted(theme)
                : Format.inputBorder(theme)
    border.width: 1

    Behavior on color { ColorAnimation { duration: 100 } }
    Behavior on border.color { ColorAnimation { duration: 100 } }

    Label {
        textFormat: Text.PlainText
        anchors.centerIn: parent
        visible: root.tick > 0
        text: root.tick === 2 ? "–" : "✓"
        color: theme.accentForeground
        font.pixelSize: 12
        font.bold: true
    }
    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: -6
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
