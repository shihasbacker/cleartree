import QtQuick
import "Format.js" as Format

// The background of every dropdown: the panel itself over a soft shadow,
// drawn with plain rectangles so it looks the same on every renderer.
Item {
    // Material's Dialog rounds its header and footer by its background's radius.
    property real radius: theme.radius
    readonly property color line: Format.inputBorder(theme)

    Repeater {
        model: 5
        Rectangle {
            required property int index
            anchors.fill: parent
            anchors.margins: -(index + 1) * 2
            anchors.topMargin: -(index + 1) * 2 + 5
            radius: theme.radius + (index + 1) * 2
            color: "black"
            opacity: (theme.light ? 0.032 : 0.11) * (5 - index) / 5
        }
    }
    Rectangle {
        anchors.fill: parent
        color: theme.background
        border.color: parent.line
        border.width: 1
        radius: theme.radius
    }
}
