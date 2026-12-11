import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "Format.js" as Format

// The selected commit, or with stash set the selected stash: its message
// and details, the files it touched, and the diff of the chosen one.
Item {
    id: root
    property alias files: fileList
    property alias split: fileSplit
    property double now: Date.now()
    property bool stash: false
    signal restoreRequested()
    signal dropRequested()
    readonly property color muted: theme.colors.dark_foreground || theme.foreground
    readonly property var info: stash ? backend.stashInfo : backend.commitInfo
    readonly property var fileEntries: stash ? backend.stashFiles : backend.commitFiles
    readonly property int selectedFile: stash ? backend.selectedStashFile : backend.selectedCommitFile
    function selectFile(index) {
        if (stash)
            backend.selectStashFile(index)
        else
            backend.selectCommitFile(index)
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        visible: root.info.sha !== undefined

        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 18
            Layout.bottomMargin: 14
            spacing: 14
            Avatar {
                visible: !root.stash
                Layout.alignment: Qt.AlignTop
                implicitWidth: 38
                implicitHeight: 38
                name: root.info.author || ""
            }
            Rectangle {
                visible: root.stash
                Layout.alignment: Qt.AlignTop
                implicitWidth: 38
                implicitHeight: 38
                radius: 19
                color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.16)
                Label {
                    anchors.centerIn: parent
                    text: "\uf187"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 16
                    color: theme.accent
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Label {
                    objectName: root.stash ? "stashSummary" : "commitSummary"
                    Layout.fillWidth: true
                    text: root.stash ? (root.info.message || qsTr("Stashed changes")) : (root.info.summary || "")
                    font.pixelSize: 17
                    font.bold: true
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
                Label {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: root.stash ? "" : (root.info.body || "")
                    wrapMode: Text.Wrap
                    maximumLineCount: 5
                    elide: Text.ElideRight
                    color: root.muted
                    font.pixelSize: 13
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Label {
                        text: root.stash ? qsTr("From %1").arg(root.info.branch || "") : (root.info.author || "")
                        font.pixelSize: 12
                        font.bold: true
                    }
                    Label {
                        Layout.fillWidth: true
                        text: Format.relative(root.info.time, root.now, translator.language)
                        font.pixelSize: 12
                        color: root.muted
                        elide: Text.ElideRight
                    }
                    Pill {
                        visible: !root.stash
                        text: String(root.info.sha || "").substring(0, 9)
                        tone: root.muted
                    }
                    Pill {
                        text: qsTr("%Ln changed files", "", root.fileEntries.length)
                        tone: root.muted
                    }
                }
                // A stash is brought back or thrown away from here.
                RowLayout {
                    visible: root.stash
                    Layout.topMargin: 4
                    spacing: 8
                    Button {
                        id: restoreButton
                        objectName: "restoreStash"
                        highlighted: true
                        enabled: backend.busy === ""
                        focusPolicy: Qt.NoFocus
                        text: qsTr("Restore")
                        Material.roundedScale: theme.radius
                        Material.elevation: 0
                        onClicked: root.restoreRequested()
                        contentItem: Label {
                            text: restoreButton.text
                            font.bold: true
                            color: theme.accentForeground
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                    Button {
                        objectName: "dropStash"
                        flat: true
                        enabled: backend.busy === ""
                        focusPolicy: Qt.NoFocus
                        text: qsTr("Delete")
                        Material.roundedScale: theme.radius
                        onClicked: root.dropRequested()
                    }
                    Label {
                        Layout.fillWidth: true
                        text: qsTr("Restoring brings these changes back into your files and removes the stash.")
                        color: root.muted
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: theme.colors.selection || theme.background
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
                SplitView.preferredWidth: 290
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
                }
            }
            DiffView {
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
        anchors.centerIn: parent
        visible: root.info.sha === undefined
        text: root.stash ? "" : qsTr("No commit selected")
        color: root.muted
    }
}
