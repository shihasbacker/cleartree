import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Format.js" as Format

Item {
    id: row
    required property var modelData
    required property int index
    required property double now
    property bool selected: false
    signal clicked()

    readonly property var tags: String(modelData.refs).split(", ")
                                    .filter(ref => ref.startsWith("tag: "))
                                    .map(ref => ref.substring(5))
    width: ListView.view.width
    height: details.implicitHeight + 24

    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        anchors.leftMargin: 6
        anchors.rightMargin: 6
        radius: 8
        color: row.selected ? Format.selected(theme)
             : area.containsMouse ? Format.hover(theme) : "transparent"
    }
    Rectangle {
        anchors.left: parent.left
        anchors.leftMargin: 23
        y: row.index === 0 ? 21 : 0
        width: 2
        height: (row.index === row.ListView.view.count - 1 ? 21 : parent.height) - y
        color: Format.border(theme)
    }
    Rectangle {
        anchors.left: parent.left
        anchors.leftMargin: 19
        y: 16
        width: 10
        height: 10
        radius: 5
        color: row.selected ? theme.accent : theme.background
        border.width: 2
        border.color: row.selected || row.modelData.unpushed ? theme.accent : Format.subtle(theme)
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        onClicked: row.clicked()
    }
    ColumnLayout {
        id: details
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 42
        anchors.rightMargin: 18
        anchors.topMargin: 12
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Label {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: row.modelData.summary
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.pixelSize: Format.bodySize
                font.weight: row.selected ? Font.DemiBold : Font.Medium
                color: row.selected ? Format.fg(theme) : theme.foreground
            }
            Pill {
                visible: row.modelData.unpushed
                text: "↑"
                ToolTip.visible: unpushedHover.hovered
                ToolTip.text: qsTr("Not pushed yet")
                HoverHandler { id: unpushedHover }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Avatar {
                implicitWidth: 16
                implicitHeight: 16
                name: row.modelData.author
            }
            Label {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: qsTr("%1 · %2").arg(row.modelData.author)
                                     .arg(Format.relative(row.modelData.time, row.now, translator.language))
                elide: Text.ElideRight
                font.pixelSize: 12
                color: Format.muted(theme)
            }
            Label {
                visible: row.width >= 320 && row.tags.length === 0
                textFormat: Text.PlainText
                text: row.modelData.shortSha
                font.family: "monospace"
                font.pixelSize: 11
                color: row.selected ? theme.accent : Format.subtle(theme)
            }
            Repeater {
                model: row.tags.slice(0, 2)
                Pill {
                    required property string modelData
                    text: modelData
                    Layout.maximumWidth: row.width / 4
                    tone: theme.colors.magenta || theme.accent
                }
            }
        }
    }
}
