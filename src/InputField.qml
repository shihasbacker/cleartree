import QtQuick
import QtQuick.Controls.Basic as Basic

// A compact text field: the placeholder stays inside it instead of floating
// above it as Material's does, so dense panels keep their rows tight.
Basic.TextField {
    id: root
    property string glyph

    implicitHeight: 36
    leftPadding: glyph !== "" ? 34 : 12
    rightPadding: 12
    font.pixelSize: 14
    color: theme.foreground
    placeholderTextColor: theme.colors.dark_foreground || theme.foreground
    selectionColor: theme.accent
    selectedTextColor: theme.accentForeground
    verticalAlignment: TextInput.AlignVCenter

    background: Rectangle {
        radius: Math.min(6, theme.radius)
        color: theme.colors.lighter_background || theme.colors.selection || theme.background
        border.width: 1
        border.color: root.activeFocus ? theme.accent : (theme.colors.selection || "transparent")

        Text {
            visible: root.glyph !== ""
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: root.glyph
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 13
            color: theme.colors.dark_foreground || theme.foreground
        }
    }
}
