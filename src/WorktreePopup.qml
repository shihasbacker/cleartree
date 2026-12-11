import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "Format.js" as Format

// The open repository's worktrees: the main folder first, then each linked
// worktree with the branch it has checked out.
Popup {
    id: root
    padding: 0
    focus: true
    // Entries from backend.repositories: the main one and its worktrees.
    property var worktrees: []
    readonly property color muted: Format.muted(theme)
    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    property int highlighted: 0

    function choose(index) {
        if (index >= 0 && index < worktrees.length) {
            backend.openRepository(worktrees[index].path)
            close()
        }
    }
    function move(step) {
        highlighted = Math.max(0, Math.min(worktrees.length - 1, highlighted + step))
    }

    onOpened: {
        highlighted = 0
        for (let i = 0; i < worktrees.length; ++i)
            if (worktrees[i].path === backend.currentPath)
                highlighted = i
        list.forceActiveFocus()
    }

    implicitHeight: Math.min(list.contentHeight + 52, 480)
    background: PopupFrame {}

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6
        LayoutMirroring.enabled: root.rightToLeft
        LayoutMirroring.childrenInherit: true

        Label {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            leftPadding: 4
            text: qsTr("Worktrees").toUpperCase()
            font.pixelSize: 10
            font.bold: true
            font.letterSpacing: 0.6
            color: root.muted
        }

        ListView {
            id: list
            objectName: "worktreeList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            focus: true
            model: root.worktrees
            boundsBehavior: Flickable.StopAtBounds
            Keys.onDownPressed: root.move(1)
            Keys.onUpPressed: root.move(-1)
            Keys.onReturnPressed: root.choose(root.highlighted)
            Keys.onEnterPressed: root.choose(root.highlighted)

            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                readonly property bool open: modelData.path === backend.currentPath
                width: ListView.view.width
                height: 48
                radius: Math.min(5, theme.radius)
                color: index === root.highlighted ? Format.selected(theme) : "transparent"

                Rectangle {
                    visible: row.open
                    width: 3
                    height: parent.height - 14
                    anchors.verticalCenter: parent.verticalCenter
                    radius: 1.5
                    color: theme.accent
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 10
                    spacing: 10
                    Label {
                        textFormat: Text.PlainText
                        text: row.modelData.worktree ? "" : ""
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 15
                        color: row.open ? theme.accent : root.muted
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Label {
                            textFormat: Text.PlainText
                            Layout.fillWidth: true
                            text: row.modelData.worktree ? row.modelData.name : qsTr("Main worktree")
                            font.bold: row.open
                            font.pixelSize: 13
                            color: row.open || row.index === root.highlighted ? Format.fg(theme) : theme.foreground
                            elide: Text.ElideRight
                        }
                        Label {
                            textFormat: Text.PlainText
                            Layout.fillWidth: true
                            text: row.modelData.worktree ? (row.modelData.branch || "")
                                                         : qsTr("%1 · %2").arg(row.modelData.name).arg(row.modelData.branch || "")
                            color: root.muted
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }
                    Pill {
                        visible: (row.modelData.behind || 0) > 0
                        text: "↓" + row.modelData.behind
                        tone: theme.colors.blue || theme.accent
                    }
                    Pill {
                        visible: (row.modelData.ahead || 0) > 0
                        text: "↑" + row.modelData.ahead
                        tone: theme.colors.green || theme.accent
                    }
                    Rectangle {
                        visible: (row.modelData.changes || 0) > 0
                        implicitWidth: 8
                        implicitHeight: 8
                        radius: 4
                        color: theme.colors.yellow || theme.accent
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: root.highlighted = row.index
                    onClicked: root.choose(row.index)
                }
            }
        }
    }
}
