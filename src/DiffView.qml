import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Cleartree 1.0
import "Format.js" as Format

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
    readonly property int totalChanged: added + removed
    // Classic 5-square GitHub diffstat meter.
    readonly property int greenBlocks: totalChanged === 0 ? 0
                                     : added === 0 ? 0
                                     : removed === 0 ? Math.min(5, added)
                                     : Math.max(1, Math.min(4, Math.round(5 * added / totalChanged)))
    readonly property int redBlocks: totalChanged === 0 ? 0
                                   : removed === 0 ? 0
                                   : added === 0 ? Math.min(5, removed)
                                   : Math.max(1, Math.min(5 - greenBlocks, Math.round(5 * removed / totalChanged)))

    // Keep the number columns aligned even when a hunk crosses a power of ten.
    readonly property int digits: String(lines.reduce((n, row) => Math.max(n, row.o, row.n), 0)).length
    readonly property int gutterWidth: 2 * Math.max(width < 500 ? 33 : 40, digits * 8 + 10)
    readonly property color addedColor: theme.colors.green || "#9ece6a"
    readonly property color removedColor: theme.colors.red || "#f7768e"
    readonly property color hunkColor: theme.colors.blue || theme.accent
    readonly property color muted: Format.muted(theme)
    readonly property color subtle: Format.subtle(theme)
    readonly property color line: Format.border(theme)

    PathMenu {
        id: filePaths
        objectName: "diffPaths"
    }
    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // The file's name, how it changed, and how many lines came and went.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 46
            visible: root.path !== ""
            color: Format.panel(theme)

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: mouse => filePaths.showPath(root.path, mouse.x, mouse.y)
            }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10
                StatusBadge {
                    visible: root.status !== ""
                    status: root.status || "M"
                }
                Label {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    visible: root.oldPath !== ""
                    text: root.oldPath + "  →  " + root.path
                    elide: Text.ElideMiddle
                    color: Format.fg(theme)
                    font.family: "monospace"
                    font.pixelSize: Format.monoSize
                }
                FilePath {
                    Layout.fillWidth: true
                    visible: root.oldPath === ""
                    path: root.path
                    emphasized: true
                    monospace: true
                }
                IconButton {
                    objectName: "filePathsButton"
                    ToolTip.visible: hovered && !down && !filePaths.visible
                    iconName: "copy"
                    text: qsTr("Copy path")
                    onClicked: {
                        const pos = mapToItem(root, width, height)
                        filePaths.showPath(root.path, pos.x - filePaths.width, pos.y + 4)
                    }
                }
                Label {
                    textFormat: Text.PlainText
                    visible: root.added > 0
                    text: "+" + root.added
                    color: root.addedColor
                    font.family: "monospace"
                    font.pixelSize: Format.monoSize
                    font.bold: true
                }
                Label {
                    textFormat: Text.PlainText
                    visible: root.removed > 0
                    text: "−" + root.removed
                    color: root.removedColor
                    font.family: "monospace"
                    font.pixelSize: Format.monoSize
                    font.bold: true
                }
                Row {
                    visible: root.totalChanged > 0 && root.width >= 480
                    spacing: 2
                    Repeater {
                        model: 5
                        Rectangle {
                            required property int index
                            width: 7
                            height: 7
                            radius: 2
                            color: index < root.greenBlocks ? root.addedColor
                                 : index < root.greenBlocks + root.redBlocks ? root.removedColor
                                 : Format.border(theme)
                        }
                    }
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: root.line
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: largeNote.implicitHeight + 14
            visible: root.note === "large"
            color: Format.tint(theme.colors.yellow || theme.accent, 0.10)
            Label {
                id: largeNote
                textFormat: Text.PlainText
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                verticalAlignment: Text.AlignVCenter
                text: qsTr("This diff is long, so only its first %L1 lines are shown.").arg(4000)
                color: root.muted
                font.pixelSize: 13
                wrapMode: Text.Wrap
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: root.line
            }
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
                id: diffRow
                required property var modelData
                required property int index
                readonly property string kind: modelData.k || ""
                readonly property bool isAdd: kind === "+"
                readonly property bool isDel: kind === "-"
                readonly property bool isHunk: kind === "h"
                width: ListView.view.width
                height: isHunk ? Math.max(32, content.implicitHeight + 12)
                               : Math.max(26, content.implicitHeight + 6)
                color: isAdd ? Format.tint(root.addedColor, theme.light ? 0.095 : 0.075)
                     : isDel ? Format.tint(root.removedColor, theme.light ? 0.095 : 0.075)
                     : isHunk ? Format.tint(root.hunkColor, 0.085)
                     : "transparent"

                // Subtle top/bottom hairline framing each hunk strip.
                Rectangle {
                    visible: diffRow.isHunk && diffRow.index > 0
                    anchors.top: parent.top
                    width: parent.width
                    height: 1
                    color: Format.tint(root.hunkColor, 0.22)
                }
                Rectangle {
                    visible: diffRow.isHunk
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 1
                    color: Format.tint(root.hunkColor, 0.18)
                }

                // Dual-tone line-number gutter, slightly richer on +/- and hunk rows.
                Rectangle {
                    id: gutter
                    width: root.gutterWidth
                    height: parent.height
                    color: diffRow.isAdd ? Format.tint(root.addedColor, 0.10)
                         : diffRow.isDel ? Format.tint(root.removedColor, 0.10)
                         : diffRow.isHunk ? Format.tint(root.hunkColor, 0.09)
                         : Format.tint(theme.foreground, theme.light ? 0.025 : 0.02)

                    // Hunk marker in the gutter instead of empty numbers.
                    Label {
                        textFormat: Text.PlainText
                        visible: diffRow.isHunk
                        anchors.centerIn: parent
                        text: "⋯"
                        color: root.hunkColor
                        font.pixelSize: 13
                        font.bold: true
                    }
                    Row {
                        visible: !diffRow.isHunk
                        height: parent.height
                        Label {
                            textFormat: Text.PlainText
                            width: gutter.width / 2
                            rightPadding: 8
                            topPadding: 5
                            horizontalAlignment: Text.AlignRight
                            text: diffRow.modelData.o > 0 ? diffRow.modelData.o : ""
                            color: diffRow.isDel ? root.removedColor : root.subtle
                            font.family: "monospace"
                            font.pixelSize: 12
                        }
                        Label {
                            textFormat: Text.PlainText
                            width: gutter.width / 2
                            rightPadding: 8
                            topPadding: 5
                            horizontalAlignment: Text.AlignRight
                            text: diffRow.modelData.n > 0 ? diffRow.modelData.n : ""
                            color: diffRow.isAdd ? root.addedColor : root.subtle
                            font.family: "monospace"
                            font.pixelSize: 12
                        }
                    }
                    // Vertical hairline separating line numbers from code.
                    Rectangle {
                        anchors.right: parent.right
                        width: 1
                        height: parent.height
                        color: diffRow.isAdd ? Format.tint(root.addedColor, 0.25)
                             : diffRow.isDel ? Format.tint(root.removedColor, 0.25)
                             : diffRow.isHunk ? Format.tint(root.hunkColor, 0.25)
                             : Format.borderSubtle(theme)
                    }
                }

                Label {
                    id: sign
                    textFormat: Text.PlainText
                    anchors.left: gutter.right
                    width: 24
                    anchors.baseline: content.baseline
                    horizontalAlignment: Text.AlignHCenter
                    text: diffRow.isDel ? "−" : diffRow.isAdd ? "+" : ""
                    color: diffRow.isAdd ? root.addedColor : diffRow.isDel ? root.removedColor : root.subtle
                    font.family: "monospace"
                    font.pixelSize: Format.monoSize
                    font.bold: diffRow.isAdd || diffRow.isDel
                }
                TextEdit {
                    id: content
                    readOnly: true
                    activeFocusOnPress: false
                    selectByMouse: false
                    activeFocusOnTab: false
                    anchors.left: sign.right
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: diffRow.modelData.t
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    color: diffRow.isHunk ? Format.mix(root.hunkColor, theme.foreground, 0.45)
                         : diffRow.kind === "\\" ? root.muted
                         : Format.fg(theme)
                    font.family: "monospace"
                    font.pixelSize: Format.monoSize

                    DiffHighlighter {
                        target: diffRow.modelData.spans ? content.textDocument : null
                        spans: diffRow.modelData.spans || []
                        tint: Format.tint(diffRow.isAdd ? root.addedColor : root.removedColor,
                                          theme.light ? 0.23 : 0.22)
                    }
                }
            }
        }
    }

    Label {
        textFormat: Text.PlainText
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
