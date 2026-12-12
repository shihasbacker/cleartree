import QtQuick
import QtQuick.Controls.Basic as Basic
import "Format.js" as Format

// A compact text field: the placeholder stays inside it instead of floating
// above it as Material's does, so dense panels keep their rows tight.
Basic.TextField {
    id: root
    property string iconName

    implicitHeight: 36
    leftPadding: iconName !== "" ? 36 : 10
    rightPadding: 10
    font.pixelSize: 14
    color: Format.fg(theme)
    placeholderTextColor: Format.subtle(theme)
    selectionColor: theme.accent
    selectedTextColor: theme.accentForeground
    verticalAlignment: TextInput.AlignVCenter

    background: Rectangle {
        radius: 6
        color: Format.inputBg(theme)
        border.width: root.activeFocus ? 1.5 : 1
        border.color: root.activeFocus ? theme.accent : Format.inputBorder(theme)

        Behavior on border.color { ColorAnimation { duration: 110 } }

        UiIcon {
            visible: root.iconName !== ""
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            name: root.iconName
            size: 16
            color: root.activeFocus ? theme.accent : Format.muted(theme)
        }
    }
}
