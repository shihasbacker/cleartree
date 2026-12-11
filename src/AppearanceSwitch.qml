import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Format.js" as Format

// Light, dark, or the system's look (the Omarchy theme), as a segmented switch.
Rectangle {
    id: root
    // Smaller, for the welcome dialog.
    property bool compact: false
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
            model: [
                { mode: "system", glyph: "\uf4a9", label: qsTr("System") },
                { mode: "light", glyph: "\uf522", label: qsTr("Light") },
                { mode: "dark", glyph: "\uf4ee", label: qsTr("Dark") }
            ]
            delegate: Rectangle {
                id: segment
                required property var modelData
                objectName: "appearance-" + modelData.mode
                readonly property bool chosen: theme.mode === modelData.mode
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Math.max(0, Math.min(6, theme.radius - 2))
                color: chosen ? theme.background
                     : segmentArea.containsMouse ? Format.hover(theme) : "transparent"
                border.width: chosen ? 1 : 0
                border.color: Format.inputBorder(theme)

                Row {
                    anchors.centerIn: parent
                    spacing: root.compact ? 6 : 7
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: segment.modelData.glyph
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: root.compact ? 12 : 13
                        color: segment.chosen ? theme.accent : Format.muted(theme)
                    }
                    Label {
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
                    onClicked: theme.mode = segment.modelData.mode
                }
            }
        }
    }
}
