import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "Format.js" as Format

// One of the toolbar segments across the top: an icon, a small caption above
// a bold value, and a caret when it opens a list.
Rectangle {
    id: root
    property string glyph
    property string caption
    property string value
    property bool dropdown: true
    property bool open: false
    property bool busy: false
    property int ahead: 0
    property int behind: 0
    signal clicked()

    implicitHeight: 54
    color: open ? theme.background
         : area.containsMouse ? Format.hover(theme)
         : "transparent"

    Behavior on color { ColorAnimation { duration: 110 } }

    // Crisp bottom accent bar while this segment's dropdown is open.
    Rectangle {
        visible: root.open
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 2
        color: theme.accent
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 12
        opacity: root.enabled ? 1.0 : 0.45

        Label {
            textFormat: Text.PlainText
            text: root.glyph
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 17
            color: root.open || root.busy ? theme.accent : Format.muted(theme)
            Layout.alignment: Qt.AlignVCenter
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Label {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: root.caption
                font.pixelSize: 11
                color: Format.muted(theme)
                elide: Text.ElideRight
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Label {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    text: root.value
                    font.pixelSize: 13
                    font.bold: true
                    color: Format.fg(theme)
                    elide: Text.ElideRight
                }
                Pill {
                    visible: root.behind > 0
                    text: "↓" + root.behind
                    tone: theme.colors.blue || theme.accent
                }
                Pill {
                    visible: root.ahead > 0
                    text: "↑" + root.ahead
                    tone: theme.colors.green || theme.accent
                }
            }
        }
        Label {
            textFormat: Text.PlainText
            visible: root.dropdown
            text: root.open ? "▴" : "▾"
            font.pixelSize: 11
            color: root.open ? theme.accent : Format.muted(theme)
            Layout.alignment: Qt.AlignVCenter
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        // Pressing outside an open list closes it before this press arrives,
        // so a click on the button of an open list would open it again.
        // Remember the list was open, and let that click only close it.
        property bool wasOpen: false
        onPressed: wasOpen = root.open || Date.now() - root.closedAt < 300
        onClicked: {
            if (!wasOpen || root.open)
                root.clicked()
            wasOpen = false
        }
    }
    property double closedAt: 0
    onOpenChanged: if (!open) closedAt = Date.now()
}
