import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Format.js" as Format

// A row of choices, one of them picked: each option is { value, label, optional icon }.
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
    implicitHeight: compact ? 34 : 40
    radius: 7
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
                radius: 4
                color: chosen ? Format.mix(theme.background, theme.accent, 0.07)
                     : segmentArea.containsMouse ? Format.mix(Format.inputBg(theme), theme.foreground, 0.05) : Format.inputBg(theme)
                border.width: chosen ? 1 : 0
                border.color: Format.tint(theme.accent, 0.30)

                Behavior on color { ColorAnimation { duration: 110 } }

                Row {
                    anchors.centerIn: parent
                    spacing: root.compact ? 6 : 7
                    UiIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: segment.modelData.icon || segment.modelData.value
                        size: root.compact ? 16 : 18
                        color: segment.chosen ? theme.accent : Format.muted(theme)
                    }
                    Label {
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        text: segment.modelData.label
                        font.pixelSize: root.compact ? 13 : 14
                        font.weight: segment.chosen ? Font.DemiBold : Font.Normal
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
