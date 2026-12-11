import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// A unified diff, as git printed it: old and new line numbers, added lines
// on green, removed lines on red, and each hunk's header between them.
Item {
    id: root
    // Code reads left to right in every language, so the diff never mirrors.
    LayoutMirroring.enabled: false
    LayoutMirroring.childrenInherit: true

    property var lines: []
    // "binary", "large", "empty", or nothing.
    property string note
    property string path
    property string oldPath
    property string status

    readonly property int added: lines.reduce((count, line) => count + (line.k === "+" ? 1 : 0), 0)
    readonly property int removed: lines.reduce((count, line) => count + (line.k === "-" ? 1 : 0), 0)

    readonly property color addedColor: theme.colors.green || "#9ece6a"
    readonly property color removedColor: theme.colors.red || "#f7768e"
    readonly property color muted: theme.colors.dark_foreground || theme.foreground

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // The file's name, how it changed, and how many lines came and went.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            visible: root.path !== ""
            color: theme.colors.dark_background || theme.background

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 10
                StatusBadge {
                    visible: root.status !== ""
                    status: root.status || "M"
                }
                Label {
                    Layout.fillWidth: true
                    text: root.oldPath !== "" ? root.oldPath + "  →  " + root.path : root.path
                    elide: Text.ElideMiddle
                    font.family: "monospace"
                    font.pixelSize: 13
                }
                Label {
                    visible: root.added > 0
                    text: "+" + root.added
                    color: root.addedColor
                    font.family: "monospace"
                    font.pixelSize: 12
                    font.bold: true
                }
                Label {
                    visible: root.removed > 0
                    text: "−" + root.removed
                    color: root.removedColor
                    font.family: "monospace"
                    font.pixelSize: 12
                    font.bold: true
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: theme.colors.selection || theme.background
            }
        }

        Label {
            Layout.fillWidth: true
            visible: root.note === "large"
            padding: 8
            leftPadding: 16
            text: qsTr("This diff is long, so only its first %L1 lines are shown.").arg(4000)
            color: root.muted
            wrapMode: Text.Wrap
        }

        ListView {
            id: list
            objectName: "diffLines"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: root.lines
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            reuseItems: true

            delegate: Rectangle {
                required property var modelData
                width: ListView.view.width
                height: Math.max(20, content.implicitHeight + 2)
                color: modelData.k === "+" ? Qt.rgba(root.addedColor.r, root.addedColor.g, root.addedColor.b, 0.13)
                     : modelData.k === "-" ? Qt.rgba(root.removedColor.r, root.removedColor.g, root.removedColor.b, 0.13)
                     : modelData.k === "h" ? (theme.colors.selection || theme.background)
                     : "transparent"

                Row {
                    id: numbers
                    height: parent.height
                    Label {
                        width: 52
                        rightPadding: 8
                        horizontalAlignment: Text.AlignRight
                        text: modelData.o > 0 ? modelData.o : ""
                        color: root.muted
                        font.family: "monospace"
                        font.pixelSize: 12
                        topPadding: 2
                    }
                    Label {
                        width: 52
                        rightPadding: 8
                        horizontalAlignment: Text.AlignRight
                        text: modelData.n > 0 ? modelData.n : ""
                        color: root.muted
                        font.family: "monospace"
                        font.pixelSize: 12
                        topPadding: 2
                    }
                    Label {
                        width: 18
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData.k === "h" || modelData.k === "\\" ? "" : modelData.k
                        color: modelData.k === "+" ? root.addedColor : modelData.k === "-" ? root.removedColor : root.muted
                        font.family: "monospace"
                        font.pixelSize: 13
                        topPadding: 1
                    }
                }
                Text {
                    id: content
                    anchors.left: numbers.right
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    topPadding: 1
                    text: modelData.t
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAnywhere
                    color: modelData.k === "h" || modelData.k === "\\" ? root.muted : theme.foreground
                    font.family: "monospace"
                    font.pixelSize: 13
                }
            }
        }
    }

    Label {
        anchors.centerIn: parent
        width: parent.width - 64
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        visible: root.lines.length === 0 && root.path !== ""
        text: root.note === "binary" ? qsTr("This is a binary file, so there is no text to compare.")
            : qsTr("Nothing to show: only the file's mode or name changed.")
        color: root.muted
    }
}
