import QtQuick

// The background of every dropdown: the panel itself over a soft shadow,
// drawn with plain rectangles so it looks the same on every renderer.
Item {
    // Material's Dialog rounds its header and footer by its background's radius.
    property real radius: theme.radius
    readonly property color line: theme.colors.selection || theme.foreground

    Repeater {
        model: 4
        Rectangle {
            required property int index
            anchors.fill: parent
            anchors.margins: -(index + 1) * 2
            anchors.topMargin: -(index + 1) * 2 + 4
            radius: theme.radius + (index + 1) * 2
            color: "black"
            opacity: (theme.light ? 0.035 : 0.09) * (4 - index) / 4
        }
    }
    Rectangle {
        anchors.fill: parent
        color: theme.background
        border.color: parent.line
        radius: theme.radius
    }
}
