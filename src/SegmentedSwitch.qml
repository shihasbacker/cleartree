import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Format.js" as Format

// A row of choices, one of them picked: each option is { value, glyph, label }.
// Each segment is named prefix + value, for the tests.
Rectangle {
    id: root
    property var options: []
    property string current
    property string prefix
    // Smaller, for the welcome dialog.
    property bool compact: false
    signal picked(string value)

    implicitWidth: compact ? 300 : 360
    implicitHeight: compact ? 32 : 36
    radius: Math.min(8, theme.radius)
    color: Format.inputBg(theme)
    border.width: 1
    border.color: Format.inputBorder(theme)

    RowLayout {
        anchors.fill: parent
        anchors.margins: 3
        spacing: 3
        Repeater {
            model: root.options
            delegate: Rectangle {
                id: segment
                required property var modelData
                objectName: root.prefix + modelData.value
                readonly property bool chosen: root.current === modelData.value
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Math.max(0, Math.min(6, theme.radius - 2))
                color: chosen ? theme.background
                     : segmentArea.containsMouse ? Format.hover(theme) : "transparent"
                border.width: chosen ? 1 : 0
                border.color: Format.inputBorder(theme)

                Behavior on color { ColorAnimation { duration: 110 } }

                Row {
                    anchors.centerIn: parent
                    spacing: root.compact ? 6 : 7
                    Label {
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        text: segment.modelData.glyph
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: root.compact ? 12 : 13
                        color: segment.chosen ? theme.accent : Format.muted(theme)
                    }
                    Label {
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        text: segment.modelData.label
                        font.pixelSize: root.compact ? 12 : 13
                        font.bold: segment.chosen
                        color: segment.chosen ? Format.fg(theme) : Format.muted(theme)
                    }
                }
                MouseArea {
                    id: segmentArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.picked(segment.modelData.value)
                }
            }
        }
    }
}
