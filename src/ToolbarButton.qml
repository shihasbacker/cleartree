import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// One of the three segments across the top: an icon, a small caption above
// a bold value, and a caret when it opens a list.
Rectangle {
    id: root
    property string glyph
    property string caption
    property string value
    property bool dropdown: true
    property bool open: false
    signal clicked()

    implicitHeight: 56
    color: open ? theme.background
         : area.containsMouse ? (theme.colors.lighter_background || theme.colors.selection)
         : "transparent"

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 14
        spacing: 12

        Label {
            text: root.glyph
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 18
            color: theme.colors.dark_foreground || theme.foreground
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            Label {
                Layout.fillWidth: true
                text: root.caption
                font.pixelSize: 11
                color: theme.colors.dark_foreground || theme.foreground
                elide: Text.ElideRight
            }
            Label {
                Layout.fillWidth: true
                text: root.value
                font.pixelSize: 14
                font.bold: true
                elide: Text.ElideRight
            }
        }
        Label {
            visible: root.dropdown
            text: root.open ? "▴" : "▾"
            color: theme.colors.dark_foreground || theme.foreground
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
