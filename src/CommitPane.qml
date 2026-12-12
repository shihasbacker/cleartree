import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "Format.js" as Format

// The selected commit, or with stash set the selected stash: its message
// and details, the files it touched, and the diff of the chosen one.
Item {
    id: root
    readonly property int preferredDiffWidth: 360
    readonly property int preferredMinimumWidth: fileList.SplitView.minimumWidth + 1 + preferredDiffWidth
    property alias files: fileList
    property alias split: fileSplit
    property double now: Date.now()
    property bool stash: false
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

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        visible: root.info.sha !== undefined

        // Commit or stash header card.
        Rectangle {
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
                Label {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: root.stash ? "" : (root.info.body || "")
                    wrapMode: Text.Wrap
                    maximumLineCount: 5
                    elide: Text.ElideRight
                    color: Format.mix(theme.background, theme.foreground, 0.80)
                    font.pixelSize: 14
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
                    Rectangle {
                        visible: root.stash
                        implicitWidth: 20
                        implicitHeight: 20
                        radius: 10
                        color: Format.tint(theme.accent, 0.16)
                        Label {
                            textFormat: Text.PlainText
                            anchors.centerIn: parent
                            text: "\uf187"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 10
                            color: theme.accent
                        }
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
                        implicitHeight: 22
                        radius: Math.min(5, theme.radius)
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
                            Label {
                                textFormat: Text.PlainText
                                anchors.verticalCenter: parent.verticalCenter
                                text: "\uf0c5"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 10
                                color: shaArea.containsMouse ? theme.accent : Format.subtle(theme)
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
                            textFormat: Text.PlainText
                            text: restoreButton.text
                            font.pixelSize: 14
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
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        text: qsTr("Restoring brings these changes back into your files and removes the stash.")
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
