import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "Format.js" as Format

// The left side of the History tab: the branch's commits, newest first,
// with their tags and the ones the remote doesn't have yet marked.
Item {
    id: root
    property alias list: commits
    property double now: Date.now()
    readonly property color muted: theme.colors.dark_foreground || theme.foreground

    ListView {
        id: commits
        objectName: "historyList"
        anchors.fill: parent
        clip: true
        model: backend.commits
        currentIndex: backend.selectedCommit
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}

        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool selected: index === backend.selectedCommit
            readonly property var tags: String(modelData.refs).split(", ")
                                            .filter(ref => ref.startsWith("tag: "))
                                            .map(ref => ref.substring(5))
            width: ListView.view.width
            height: 58
            color: selected ? (theme.colors.selection || theme.background)
                 : area.containsMouse ? Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.04)
                 : "transparent"

            Rectangle {
                visible: row.selected
                width: 3
                height: parent.height
                color: theme.accent
            }
            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                onClicked: backend.selectCommit(row.index)
            }
            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.leftMargin: 52
                anchors.right: parent.right
                height: 1
                color: theme.colors.selection || theme.background
                opacity: 0.5
            }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 12
                spacing: 12
                Avatar { name: row.modelData.author }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Label {
                        Layout.fillWidth: true
                        text: row.modelData.summary
                        elide: Text.ElideRight
                        font.pixelSize: 13
                        font.bold: row.selected
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Label {
                            Layout.fillWidth: true
                            text: qsTr("%1 · %2").arg(row.modelData.author)
                                                 .arg(Format.relative(row.modelData.time, root.now, translator.language))
                            elide: Text.ElideRight
                            font.pixelSize: 11
                            color: root.muted
                        }
                        Repeater {
                            model: row.tags.slice(0, 2)
                            Pill {
                                required property string modelData
                                text: modelData
                                tone: theme.colors.magenta || theme.accent
                            }
                        }
                    }
                }
                Pill {
                    visible: row.modelData.unpushed
                    text: "↑"
                    ToolTip.visible: unpushedHover.hovered
                    ToolTip.text: qsTr("Not pushed yet")
                    HoverHandler { id: unpushedHover }
                }
            }
        }

        Label {
            anchors.centerIn: parent
            width: parent.width - 48
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            visible: commits.count === 0
            text: backend.unborn ? qsTr("No commits yet") : ""
            color: root.muted
        }
    }
}
