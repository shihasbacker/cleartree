import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Format.js" as Format

// Keep the two versions in one scrolling list, even in side-by-side mode.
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
    property bool workingTree: false
    signal resolveRequested(string path)
    signal conflictRequested(string path)
    property bool preferSplit: false
    readonly property bool canSplit: width >= 620 && lines.length > 0
    readonly property bool split: preferSplit && canSplit
    signal modePicked(bool sideBySide)

    // Switching layouts changes row indexes. Keep the same line in view.
    function pickMode(sideBySide) {
        if (sideBySide === split)
            return
        const row = list.itemAt(1, list.contentY + 1)?.modelData
        const line = row?.left || row?.right || row
        modePicked(sideBySide)
        if (!line || (!line.o && !line.n))
            return
        const index = list.model.findIndex(entry => line.o
            ? (entry.left || entry).o === line.o : (entry.right || entry).n === line.n)
        if (index >= 0)
            list.positionViewAtIndex(index, ListView.Beginning)
    }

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
    readonly property int numberWidth: Math.max(width < 500 || split ? 33 : 40, digits * 8 + 10)
    readonly property color addedColor: theme.colors.green || "#9ece6a"
    readonly property color removedColor: theme.colors.red || "#f7768e"
    readonly property color muted: Format.muted(theme)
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
            Layout.preferredHeight: 56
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
                Rectangle {
                    visible: root.canSplit
                    Layout.leftMargin: 6
                    implicitWidth: modes.implicitWidth + 6
                    implicitHeight: 34
                    radius: 8
                    color: Format.inputBg(theme)
                    border.color: Format.border(theme)
                    Row {
                        id: modes
                        anchors.centerIn: parent
                        spacing: 2
                        component ModeButton: IconButton {
                            id: mode
                            required property bool sideBySide
                            implicitWidth: root.width >= 800 ? modeIcon.width + caption.implicitWidth + 26 : 31
                            checked: root.split === sideBySide
                            iconName: sideBySide ? "split" : "unified"
                            text: sideBySide ? qsTr("Side by side") : qsTr("Unified diff")
                            ToolTip.text: text + "  ·  Ctrl+Shift+D"
                            onClicked: root.pickMode(sideBySide)
                            contentItem: Item {
                                Row {
                                    anchors.centerIn: parent
                                    spacing: 6
                                    UiIcon {
                                        id: modeIcon
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: mode.iconName
                                        size: 16
                                        color: mode.checked ? theme.accent : root.muted
                                    }
                                    Label {
                                        id: caption
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: root.width >= 800
                                        textFormat: Text.PlainText
                                        text: mode.text
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        color: mode.checked ? Format.fg(theme) : root.muted
                                    }
                                }
                            }
                            background: Rectangle {
                                radius: 6
                                color: parent.checked ? Format.selected(theme)
                                     : parent.hovered || parent.visualFocus ? Format.hover(theme) : "transparent"
                            }
                        }
                        ModeButton { objectName: "unifiedMode"; sideBySide: false }
                        ModeButton { objectName: "splitMode"; sideBySide: true }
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
            id: conflictBar
            objectName: "conflictBar"
            Layout.fillWidth: true
            Layout.preferredHeight: conflictTools.implicitHeight + 20
            visible: root.workingTree && root.status === "U" && backend.conflicts.includes(root.path)
            readonly property int index: backend.conflicts.indexOf(root.path)
            readonly property color tone: theme.colors.yellow
            color: Format.tint(tone, 0.09)

            GridLayout {
                id: conflictTools
                anchors.fill: parent
                anchors.margins: 10
                anchors.leftMargin: 14
                columns: root.width < 680 ? 1 : 2
                columnSpacing: 10
                rowSpacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    UiIcon { name: "warning"; color: conflictBar.tone }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Label {
                            textFormat: Text.PlainText
                            text: qsTr("Conflict %1 of %2").arg(conflictBar.index + 1).arg(backend.conflicts.length)
                            color: Format.fg(theme)
                            font.weight: Font.DemiBold
                        }
                        Label {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: qsTr("Save your edits, then mark the file resolved.")
                            wrapMode: Text.Wrap
                            font.pixelSize: 12
                            color: root.muted
                        }
                    }
                    IconButton {
                        visible: backend.conflicts.length > 1
                        iconName: "down"
                        text: qsTr("Next conflict")
                        onClicked: root.conflictRequested(backend.conflicts[(conflictBar.index + 1) % backend.conflicts.length])
                    }
                }
                RowLayout {
                    spacing: 8
                    ActionButton {
                        iconName: "editor"
                        cornerRadius: 8
                        text: qsTr("Open in editor")
                        onClicked: backend.openChangedFile(root.path)
                    }
                    ActionButton {
                        objectName: "markResolved"
                        iconName: "check"
                        primary: true
                        cornerRadius: 8
                        text: qsTr("Mark resolved")
                        enabled: backend.busy === ""
                        onClicked: root.resolveRequested(root.path)
                    }
                }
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
            model: root.split ? Format.splitDiff(root.lines) : root.lines
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            reuseItems: true

            delegate: Item {
                id: diffRow
                required property var modelData
                readonly property bool paired: modelData.k === undefined
                width: ListView.view.width
                height: Math.max(first.implicitHeight, second.item ? second.item.implicitHeight : 0)

                DiffLine {
                    id: first
                    width: diffRow.paired ? Math.floor(parent.width / 2) : parent.width
                    height: parent.height
                    line: diffRow.paired ? diffRow.modelData.left : diffRow.modelData
                    numberWidth: root.numberWidth
                    split: root.split
                }
                Loader {
                    id: second
                    active: diffRow.paired
                    anchors.left: first.right
                    anchors.right: parent.right
                    height: parent.height
                    sourceComponent: DiffLine {
                        line: diffRow.modelData.right
                        numberWidth: root.numberWidth
                        split: true
                        rightSide: true
                    }
                }
                Rectangle {
                    visible: diffRow.paired
                    x: first.width
                    width: 1
                    height: parent.height
                    color: Format.inputBorder(theme)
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
