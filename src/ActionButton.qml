import QtQuick
import QtQuick.Controls
import "Format.js" as Format

// A clean call-to-action: an optional icon and a label, filled with the
// accent when it is the thing to do next, outlined when it is only on offer.
// While busy the icon turns, and the button waits.
AbstractButton {
    id: root
    property string glyph
    property bool primary: false
    property bool busy: false

    readonly property color tone: primary ? theme.accent : Format.fg(theme)

    implicitHeight: 36
    implicitWidth: content.implicitWidth + 36
    focusPolicy: Qt.NoFocus
    hoverEnabled: true
    opacity: enabled || busy ? 1 : 0.5

    background: Rectangle {
        radius: Math.min(8, theme.radius)
        color: root.primary
               ? (root.down ? Qt.darker(theme.accent, 1.12) : root.hovered ? Qt.lighter(theme.accent, 1.08) : theme.accent)
               : (root.down ? Format.selected(theme) : root.hovered ? Format.hover(theme) : "transparent")
        border.width: root.primary ? 0 : 1
        border.color: root.hovered ? Format.inputBorder(theme) : Format.border(theme)
        Behavior on color { ColorAnimation { duration: 110 } }
    }

    contentItem: Item {
        implicitWidth: content.implicitWidth
        implicitHeight: content.implicitHeight
        Row {
            id: content
            anchors.centerIn: parent
            spacing: 8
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
                font.bold: true
                color: root.primary ? theme.accentForeground : Format.fg(theme)
            }
        }
    }
}
