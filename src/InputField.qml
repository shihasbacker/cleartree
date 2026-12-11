import QtQuick
import QtQuick.Controls.Basic as Basic
import "Format.js" as Format

// A compact text field: the placeholder stays inside it instead of floating
// above it as Material's does, so dense panels keep their rows tight.
Basic.TextField {
    id: root
    property string glyph

    implicitHeight: 34
    leftPadding: glyph !== "" ? 32 : 10
    rightPadding: 10
    font.pixelSize: 13
    color: Format.fg(theme)
    placeholderTextColor: Format.subtle(theme)
    selectionColor: theme.accent
    selectedTextColor: theme.accentForeground
    verticalAlignment: TextInput.AlignVCenter

    background: Rectangle {
        radius: Math.min(6, theme.radius)
        color: Format.inputBg(theme)
        border.width: root.activeFocus ? 1.5 : 1
        border.color: root.activeFocus ? theme.accent : Format.inputBorder(theme)

        Behavior on border.color { ColorAnimation { duration: 110 } }

        Text {
            textFormat: Text.PlainText
            visible: root.glyph !== ""
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: root.glyph
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 12
            color: root.activeFocus ? theme.accent : Format.muted(theme)
        }
    }
}
