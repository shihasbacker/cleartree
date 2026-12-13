import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import "Format.js" as Format

Basic.ToolButton {
    id: control
    required property string iconName
    property int iconSize: 16
    implicitWidth: 28
    implicitHeight: 28
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    Accessible.name: text
    ToolTip.text: text
    ToolTip.visible: hovered && !down
    ToolTip.delay: 450
    background: Rectangle {
        radius: 6
        color: control.down ? Format.selected(theme)
             : control.hovered || control.visualFocus ? Format.hover(theme) : "transparent"
    }
    contentItem: Item {
        UiIcon {
            anchors.centerIn: parent
            name: control.iconName
            size: control.iconSize
            color: control.checked || control.hovered || control.visualFocus ? theme.accent : Format.muted(theme)
        }
    }
}
