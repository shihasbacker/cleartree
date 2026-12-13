import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Format.js" as Format

// The selected commit, or with stash set the selected stash: its message
// and details, the files it touched, and the diff of the chosen one.
Item {
    id: root
    readonly property int preferredDiffWidth: 360
    readonly property int preferredMinimumWidth: fileList.SplitView.minimumWidth + 1 + preferredDiffWidth
    property alias files: fileList
    property alias diffView: diff
    property alias split: fileSplit
    property double now: Date.now()
    property bool stash: false
    signal undoRequested(string sha)
    signal restoreRequested()
    signal dropRequested()
    readonly property color muted: Format.muted(theme)
    readonly property color line: Format.border(theme)
    readonly property var info: stash ? backend.stashInfo : backend.commitInfo
    readonly property var fileEntries: stash ? backend.stashFiles : backend.commitFiles
    readonly property int selectedFile: stash ? backend.selectedStashFile : backend.selectedCommitFile
    function selectFile(index) {
        if (stash)
            backend.selectStashFile(index)
        else
            backend.selectCommitFile(index)
    }

    PathMenu { id: filePaths }
    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        visible: root.info.sha !== undefined

        // Commit or stash header card.
        Rectangle {
            objectName: root.stash ? "stashHeaderCard" : "commitHeader"
            Layout.fillWidth: true
            Layout.preferredHeight: headerContent.implicitHeight + 28
            color: Format.panel(theme)

            ColumnLayout {
                id: headerContent
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.topMargin: 14
                anchors.bottomMargin: 14
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14
                    Label {
                        textFormat: Text.PlainText
                        objectName: root.stash ? "stashSummary" : "commitSummary"
                        Layout.fillWidth: true
                        text: root.stash ? (root.info.message || qsTr("Stashed changes")) : (root.info.summary || "")
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                        color: Format.fg(theme)
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                    ActionButton {
                        objectName: "undoCommit"
                        visible: !root.stash && backend.undoableCommit !== "" && root.info.sha === backend.undoableCommit
                        enabled: backend.busy === ""
                        iconName: "restore"
                        text: qsTr("Undo commit")
                        cornerRadius: 8
                        onClicked: root.undoRequested(root.info.sha)
                    }
                }
                Label {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: root.stash ? "" : (root.info.body || "")
                    wrapMode: Text.Wrap
                    maximumLineCount: 5
                    elide: Text.ElideRight
                    color: Format.mix(theme.background, theme.foreground, 0.80)
                    font.pixelSize: Format.bodySize
                    lineHeight: 1.35
                }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: 8

                    Avatar {
                        visible: !root.stash
                        implicitWidth: 20
                        implicitHeight: 20
                        name: root.info.author || ""
                    }
                    UiIcon {
                        visible: root.stash
                        name: "branch"
                        size: 16
                        color: theme.accent
                    }
                    Label {
                        textFormat: Text.PlainText
                        Layout.maximumWidth: root.width * 0.32
                        elide: Text.ElideRight
                        text: root.stash ? qsTr("From %1").arg(root.info.branch || "") : (root.info.author || "")
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Format.fg(theme)
                    }
                    Label {
                        textFormat: Text.PlainText
                        text: "·"
                        font.pixelSize: 13
                        color: Format.subtle(theme)
                    }
                    Label {
                        textFormat: Text.PlainText
                        text: Format.relative(root.info.time, root.now, translator.language)
                        font.pixelSize: 13
                        color: root.muted
                        elide: Text.ElideRight
                        Layout.maximumWidth: 180
                    }
                    Item { Layout.fillWidth: true }
                    // Click to copy the full commit SHA.
                    Rectangle {
                        id: shaBadge
                        visible: !root.stash
                        implicitWidth: shaRow.implicitWidth + 14
                        implicitHeight: 26
                        radius: 6
                        color: shaArea.containsMouse ? Format.hover(theme) : Format.inputBg(theme)
                        border.width: 1
                        border.color: shaArea.containsMouse ? Format.muted(theme) : Format.inputBorder(theme)

                        Row {
                            id: shaRow
                            anchors.centerIn: parent
                            spacing: 5
                            Label {
                                textFormat: Text.PlainText
                                anchors.verticalCenter: parent.verticalCenter
                                text: String(root.info.sha || "").substring(0, 8)
                                font.family: "monospace"
                                font.pixelSize: 11
                                color: shaArea.containsMouse ? Format.fg(theme) : root.muted
                            }
                            UiIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "copy"
                                size: 13
                                color: shaArea.containsMouse ? theme.accent : Format.muted(theme)
                            }
                        }
                        MouseArea {
                            id: shaArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.info.sha) backend.copyText(String(root.info.sha))
                        }
                        ToolTip.visible: shaArea.containsMouse
                        ToolTip.text: qsTr("Copy commit SHA")
                    }
                    Pill {
                        text: qsTr("%Ln changed files", "", root.fileEntries.length)
                        tone: root.muted
                    }
                }
                // A stash is brought back or thrown away from here.
                GridLayout {
                    visible: root.stash
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    columns: root.width < 430 ? 1 : 2
                    columnSpacing: 14
                    rowSpacing: 8
                    RowLayout {
                        spacing: 8
                        ActionButton {
                            objectName: "restoreStash"
                            primary: true
                            iconName: "restore"
                            cornerRadius: 8
                            enabled: backend.busy === ""
                            text: qsTr("Restore")
                            onClicked: root.restoreRequested()
                        }
                        ActionButton {
                            objectName: "dropStash"
                            destructive: true
                            iconName: "trash"
                            cornerRadius: 8
                            enabled: backend.busy === ""
                            text: qsTr("Delete")
                            onClicked: root.dropRequested()
                        }
                    }
                    Label {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        text: qsTr("Restore applies these changes and removes the stash.")
                        color: root.muted
                        font.pixelSize: 13
                        wrapMode: Text.Wrap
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

        SplitView {
            id: fileSplit
            Layout.fillWidth: true
            Layout.fillHeight: true
            orientation: Qt.Horizontal
            handle: PaneHandle {}

            ListView {
                id: fileList
                objectName: "commitFiles"
                topMargin: 4
                implicitWidth: Math.round(Math.min(280, fileSplit.width * 0.31))
                SplitView.maximumWidth: Math.max(SplitView.minimumWidth, fileSplit.width - root.preferredDiffWidth - 1)
                SplitView.minimumWidth: 160
                clip: true
                model: root.fileEntries
                currentIndex: root.selectedFile
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}

                delegate: FileRow {
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    path: modelData.path
                    status: modelData.status
                    selected: index === root.selectedFile
                    onClicked: root.selectFile(index)
                    onContextRequested: {
                        const pos = mapToItem(root, 18, height)
                        filePaths.showPath(path, pos.x, pos.y)
                    }
                }
            }
            DiffView {
                id: diff
                objectName: root.stash ? "stashDiff" : "commitDiff"
                SplitView.fillWidth: true
                SplitView.minimumWidth: 240
                readonly property var file: root.fileEntries[root.selectedFile]
                lines: root.stash ? backend.stashDiff : backend.commitDiff
                note: root.stash ? backend.stashDiffNote : backend.commitDiffNote
                path: file ? file.path : ""
                oldPath: file ? file.oldPath : ""
                status: file ? file.status : ""
            }
        }
    }

    Label {
        textFormat: Text.PlainText
        anchors.centerIn: parent
        visible: root.info.sha === undefined
        text: root.stash ? "" : qsTr("No commit selected")
        color: root.muted
    }
}
