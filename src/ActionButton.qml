import QtQuick
import QtQuick.Controls
import "Format.js" as Format

// A clean call-to-action: an optional icon and a label, filled with the
// accent when it is the thing to do next, outlined when it is only on offer.
// While busy the icon turns, and the button waits.
AbstractButton {
    id: root
    property string glyph
    property string iconName
    property real cornerRadius: Math.min(8, theme.radius)
    property bool primary: false
    property bool destructive: false
    property bool busy: false

    readonly property color danger: theme.colors.red || "#f7768e"
    readonly property color tone: primary ? theme.accentForeground
                                : destructive ? (theme.light ? Qt.darker(danger, 1.2) : danger)
                                : Format.fg(theme)

    implicitHeight: 36
    implicitWidth: content.implicitWidth + (iconName ? 26 : 36)
    focusPolicy: Qt.NoFocus
    hoverEnabled: true
    opacity: enabled || busy ? 1 : 0.5

    background: Rectangle {
        radius: root.cornerRadius
        color: root.primary
               ? (root.down ? Qt.darker(theme.accent, 1.12) : root.hovered ? Qt.lighter(theme.accent, 1.08) : theme.accent)
               : root.destructive ? Format.tint(root.danger, root.down ? 0.20 : root.hovered ? 0.14 : 0.08)
               : (root.down ? Format.selected(theme) : root.hovered ? Format.hover(theme) : "transparent")
        border.width: root.primary ? 0 : 1
        border.color: root.destructive ? Format.tint(root.danger, root.hovered ? 0.42 : 0.22)
                    : root.hovered ? Format.inputBorder(theme) : Format.border(theme)
        Behavior on color { ColorAnimation { duration: 110 } }
    }

    contentItem: Item {
        implicitWidth: content.implicitWidth
        implicitHeight: content.implicitHeight
        Row {
            id: content
            anchors.centerIn: parent
            spacing: 8
            UiIcon {
                visible: root.iconName !== ""
                name: root.iconName
                anchors.verticalCenter: parent.verticalCenter
                size: 16
                color: root.tone
            }
            Label {
                id: icon
                textFormat: Text.PlainText
                visible: root.glyph !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: root.glyph
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 14
                color: root.primary ? theme.accentForeground : Format.muted(theme)
                RotationAnimator on rotation {
                    running: root.busy
                    from: 0
                    to: 360
                    duration: 900
                    loops: Animation.Infinite
                    onRunningChanged: if (!running) icon.rotation = 0
                }
            }
            Label {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: root.text
                font.pixelSize: 14
                font.weight: root.iconName ? Font.DemiBold : Font.Bold
                color: root.tone
            }
        }
    }
}
